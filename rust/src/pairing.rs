//! 6-digit nonce-committed code pairing over `Purpose::Pair`.
//!
//! Mirrors `crates/caskade-sync/src/pairing.rs` byte for byte on the wire:
//!
//! ```text
//! dialler                                   acceptor
//!   Commit { sha256(nonce_d), device } ──▶
//!                                       ◀── Nonce { nonce_a, device }
//!   Reveal { nonce_d }                 ──▶   (checks the commitment)
//!   both show code(id_d, id_a, nonce_d, nonce_a)
//!   Confirm { grant } or Cancel        ◀─▶   Confirm { grant } or Cancel
//! ```
//!
//! Commitment uses domain separator `caskade-pair-commit/1`, and the 6-digit
//! verification code uses domain separator `caskade-pair-code/1` over
//! `(dialler_id, acceptor_id, dialler_nonce, acceptor_nonce)`.

#![forbid(unsafe_code)]

use std::fmt;
use std::future::Future;
use std::time::Duration;

use iroh::endpoint::{Connection, Side};
use iroh::{EndpointAddr, EndpointId};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::client::{
    ClientError, FrameReader, FrameWriter, PairedPeer, end_session, observed_addr,
};
use crate::protocol::DeviceInfo;
use crate::ticket::Grant;

/// The longest pairing message this build reads (newline excluded).
pub const MAX_PAIR_MESSAGE_BYTES: usize = 1024;

/// How long a protocol step may take, apart from the users' decision.
pub const STEP_TIMEOUT: Duration = Duration::from_secs(15);

/// How long the users get to compare codes and confirm.
pub const DECISION_TIMEOUT: Duration = Duration::from_secs(120);

/// Maximum device name length accepted from peers, matching `caskade-sync`.
const MAX_NAME_CHARS: usize = 64;

const COMMIT_DOMAIN: &[u8] = b"caskade-pair-commit/1";
const CODE_DOMAIN: &[u8] = b"caskade-pair-code/1";

/// Pairing frames exchanged on a `Purpose::Pair` stream.
///
/// Field names and tags match `crates/caskade-sync/src/pairing.rs` byte for byte.
#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub(crate) enum PairMessage {
    Commit {
        commitment: String,
        device: DeviceInfo,
    },
    Nonce {
        nonce: String,
        device: DeviceInfo,
    },
    Reveal {
        nonce: String,
    },
    Confirm {
        grant: Grant,
    },
    Cancel,
    Hello {
        device: DeviceInfo,
        grant: Grant,
    },
    Welcome {
        device: DeviceInfo,
        grant: Grant,
    },
}

/// An in-flight code pairing whose 6-digit verification code is ready to display,
/// awaiting mutual confirmation from both users.
pub struct CodePairing {
    conn: Connection,
    writer: FrameWriter,
    reader: FrameReader,
    peer_info: DeviceInfo,
    code: String,
}

impl fmt::Debug for CodePairing {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("CodePairing")
            .field("peer", &self.conn.remote_id())
            .field("peer_info", &self.peer_info)
            .finish_non_exhaustive()
    }
}

impl CodePairing {
    /// Runs the commit/nonce/reveal exchange on a `Purpose::Pair` session
    /// opened without a grant. Supports both dialler and acceptor roles based
    /// on `conn.side()`.
    pub(crate) async fn begin(
        conn: Connection,
        writer: FrameWriter,
        reader: FrameReader,
        local_id: EndpointId,
        me: &DeviceInfo,
    ) -> Result<Self, ClientError> {
        Self::begin_with_timeout(conn, writer, reader, local_id, me, STEP_TIMEOUT).await
    }

    pub(crate) async fn begin_with_timeout(
        conn: Connection,
        mut writer: FrameWriter,
        mut reader: FrameReader,
        local_id: EndpointId,
        me: &DeviceInfo,
        step_timeout: Duration,
    ) -> Result<Self, ClientError> {
        let own_nonce = random_nonce();
        let dialler = conn.side() == Side::Client;

        let exchange = within(step_timeout, async {
            if dialler {
                writer
                    .write(&PairMessage::Commit {
                        commitment: hex_encode(&commitment(&own_nonce)),
                        device: me.clone(),
                    })
                    .await?;
                let PairMessage::Nonce { nonce, device } =
                    reader.read::<PairMessage>(MAX_PAIR_MESSAGE_BYTES).await?
                else {
                    return Err(ClientError::Malformed);
                };
                let peer_nonce = parse_nonce(&nonce)?;
                writer
                    .write(&PairMessage::Reveal {
                        nonce: hex_encode(&own_nonce),
                    })
                    .await?;
                Ok((device, peer_nonce))
            } else {
                let PairMessage::Commit {
                    commitment: commit,
                    device,
                } = reader.read::<PairMessage>(MAX_PAIR_MESSAGE_BYTES).await?
                else {
                    return Err(ClientError::Malformed);
                };
                writer
                    .write(&PairMessage::Nonce {
                        nonce: hex_encode(&own_nonce),
                        device: me.clone(),
                    })
                    .await?;
                let PairMessage::Reveal { nonce } =
                    reader.read::<PairMessage>(MAX_PAIR_MESSAGE_BYTES).await?
                else {
                    return Err(ClientError::Malformed);
                };
                let peer_nonce = parse_nonce(&nonce)?;
                if hex_encode(&commitment(&peer_nonce)) != commit {
                    return Err(ClientError::Malformed);
                }
                Ok((device, peer_nonce))
            }
        })
        .await;

        let (peer_info, peer_nonce) = match exchange {
            Ok(result) => result,
            Err(error) => {
                writer.finish();
                conn.close(0u32.into(), b"error");
                return Err(error);
            }
        };

        let peer = conn.remote_id();
        let code = if dialler {
            derive_code(local_id, peer, &own_nonce, &peer_nonce)
        } else {
            derive_code(peer, local_id, &peer_nonce, &own_nonce)
        };

        Ok(Self {
            conn,
            writer,
            reader,
            peer_info: clean_device_info(peer_info),
            code,
        })
    }

    /// The 6-digit verification code both devices show.
    pub fn code(&self) -> &str {
        &self.code
    }

    /// The peer's TLS-authenticated `iroh` endpoint ID.
    pub fn peer(&self) -> EndpointId {
        self.conn.remote_id()
    }

    /// The peer's sanitised device metadata.
    pub fn peer_info(&self) -> &DeviceInfo {
        &self.peer_info
    }

    /// The peer's observed network address on this connection.
    pub fn addr(&self) -> EndpointAddr {
        observed_addr(&self.conn)
    }

    /// Waits for this user's decision and the peer's.
    ///
    /// `decision` resolves to `true` when this user confirms, or `false` when
    /// they cancel. Completes with [`PairedPeer`] only when both sides confirm;
    /// returns [`ClientError::Cancelled`] if either cancels, and
    /// [`ClientError::TimedOut`] if mutual confirmation does not complete
    /// within [`DECISION_TIMEOUT`].
    pub async fn finish(
        self,
        decision: impl Future<Output = bool>,
        grant_in: Grant,
    ) -> Result<PairedPeer, ClientError> {
        self.finish_with_timeout(decision, grant_in, DECISION_TIMEOUT)
            .await
    }

    pub(crate) async fn finish_with_timeout(
        self,
        decision: impl Future<Output = bool>,
        grant_in: Grant,
        decision_timeout: Duration,
    ) -> Result<PairedPeer, ClientError> {
        let Self {
            conn,
            mut writer,
            mut reader,
            peer_info,
            ..
        } = self;

        let result = within(decision_timeout, async {
            let mut decision = Box::pin(decision);
            let mut peer_grant: Option<Grant> = None;
            let mut decided = false;
            loop {
                if decided && peer_grant.is_some() {
                    break;
                }
                tokio::select! {
                    confirmed = &mut decision, if !decided => {
                        decided = true;
                        if !confirmed {
                            let _ = writer.write(&PairMessage::Cancel).await;
                            return Err(ClientError::Cancelled);
                        }
                        writer.write(&PairMessage::Confirm { grant: grant_in }).await?;
                    }
                    message = reader.read::<PairMessage>(MAX_PAIR_MESSAGE_BYTES), if peer_grant.is_none() => {
                        match message? {
                            PairMessage::Confirm { grant } => peer_grant = Some(grant),
                            PairMessage::Cancel => return Err(ClientError::Cancelled),
                            _ => return Err(ClientError::Malformed),
                        }
                    }
                }
            }
            Ok(peer_grant.expect("the loop ends once the peer confirmed"))
        })
        .await;

        let peer = conn.remote_id();
        let addr = observed_addr(&conn);
        match result {
            Ok(grant_out) => {
                end_session(conn, writer, reader).await;
                Ok(PairedPeer {
                    endpoint_id: peer.to_string(),
                    info: peer_info,
                    addr,
                    grant_in,
                    grant_out,
                })
            }
            Err(ClientError::Cancelled) => {
                end_session(conn, writer, reader).await;
                Err(ClientError::Cancelled)
            }
            Err(error) => {
                writer.finish();
                conn.close(0u32.into(), b"done");
                Err(error)
            }
        }
    }

    /// Ends the pairing on this side without waiting for the peer's decision.
    pub async fn cancel(self) {
        let Self {
            conn,
            mut writer,
            reader,
            ..
        } = self;
        let _ = tokio::time::timeout(STEP_TIMEOUT, writer.write(&PairMessage::Cancel)).await;
        end_session(conn, writer, reader).await;
    }
}

/// Derives the 6-digit verification code for a pairing between `dialler` and
/// `acceptor`, matching `crates/caskade-sync/src/pairing.rs::code` byte for byte.
pub fn derive_code(
    dialler: EndpointId,
    acceptor: EndpointId,
    dialler_nonce: &[u8; 32],
    acceptor_nonce: &[u8; 32],
) -> String {
    let mut hash = Sha256::new();
    hash.update(CODE_DOMAIN);
    hash.update(dialler.as_bytes());
    hash.update(acceptor.as_bytes());
    hash.update(dialler_nonce);
    hash.update(acceptor_nonce);
    let digest: [u8; 32] = hash.finalize().into();
    let mut head = [0u8; 8];
    head.copy_from_slice(&digest[..8]);
    format!("{:06}", u64::from_be_bytes(head) % 1_000_000)
}

pub(crate) fn commitment(nonce: &[u8; 32]) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(COMMIT_DOMAIN);
    hash.update(nonce);
    hash.finalize().into()
}

pub(crate) fn hex_encode(bytes: &[u8]) -> String {
    const DIGITS: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for &byte in bytes {
        out.push(DIGITS[usize::from(byte >> 4)] as char);
        out.push(DIGITS[usize::from(byte & 0x0f)] as char);
    }
    out
}

pub(crate) fn clean_device_info(info: DeviceInfo) -> DeviceInfo {
    DeviceInfo {
        name: clean_name(&info.name),
        ..info
    }
}

/// Trims a peer device name, strips control characters, and caps it to
/// [`MAX_NAME_CHARS`], matching `crates/caskade-sync/src/device.rs::clean_name`.
pub(crate) fn clean_name(name: &str) -> String {
    name.trim()
        .chars()
        .filter(|c| !c.is_control())
        .take(MAX_NAME_CHARS)
        .collect::<String>()
        .trim_end()
        .to_owned()
}

fn random_nonce() -> [u8; 32] {
    *Grant::generate().as_bytes()
}

fn parse_nonce(text: &str) -> Result<[u8; 32], ClientError> {
    let grant = Grant::parse_hex(text).ok_or(ClientError::Malformed)?;
    Ok(*grant.as_bytes())
}

async fn within<T>(
    limit: Duration,
    exchange: impl Future<Output = Result<T, ClientError>>,
) -> Result<T, ClientError> {
    match tokio::time::timeout(limit, exchange).await {
        Ok(result) => result,
        Err(_) => Err(ClientError::TimedOut),
    }
}

#[cfg(test)]
mod tests {
    use std::net::{Ipv4Addr, SocketAddrV4};

    use iroh::endpoint::{PortmapperConfig, presets};
    use iroh::{Endpoint, RelayMode, SecretKey};
    use tokio::sync::oneshot;

    use super::*;
    use crate::client::{Answer, AnswerLine, CompanionClient, Offer};
    use crate::protocol::{ALPN, DeviceKind, DeviceOs, MAX_OPENING_BYTES, Purpose};

    async fn bind_loopback_acceptor() -> Endpoint {
        Endpoint::builder(presets::Minimal)
            .relay_mode(RelayMode::Disabled)
            .clear_address_lookup()
            .portmapper_config(PortmapperConfig::Disabled)
            .clear_ip_transports()
            .alpns(vec![ALPN.to_vec()])
            .bind_addr(SocketAddrV4::new(Ipv4Addr::LOCALHOST, 0))
            .unwrap()
            .bind()
            .await
            .unwrap()
    }

    async fn accept_pair_opening(host: &Endpoint) -> (Connection, FrameWriter, FrameReader, Offer) {
        let incoming = host.accept().await.expect("incoming connection");
        let conn = incoming.await.expect("accept connection");
        let (send, recv) = conn.accept_bi().await.expect("accept bi stream");
        let mut writer = FrameWriter::new(send);
        let mut reader = FrameReader::new(recv);
        let offer: Offer = reader
            .read(MAX_OPENING_BYTES)
            .await
            .expect("read opening offer");
        assert_eq!(offer.purpose, Purpose::Pair);
        assert!(offer.grant.is_none());
        writer
            .write(&AnswerLine {
                answer: Answer::Accepted,
            })
            .await
            .expect("write accepted answer");
        (conn, writer, reader, offer)
    }

    #[test]
    fn code_derivation_matches_desktop_caskade_vectors_and_leading_zeros() {
        // Fixed keys matching desktop `caskade-sync::pairing::code`.
        let dialler = SecretKey::from_bytes(&[7u8; 32]).public();
        let acceptor = SecretKey::from_bytes(&[11u8; 32]).public();
        let dialler_nonce = [0x11u8; 32];
        let acceptor_nonce = [0x22u8; 32];

        // Compute the expected digest independently with the desktop formula.
        let mut h = Sha256::new();
        h.update(b"caskade-pair-code/1");
        h.update(dialler.as_bytes());
        h.update(acceptor.as_bytes());
        h.update(dialler_nonce);
        h.update(acceptor_nonce);
        let digest: [u8; 32] = h.finalize().into();
        let expected = format!(
            "{:06}",
            u64::from_be_bytes(digest[..8].try_into().unwrap()) % 1_000_000
        );

        let derived = derive_code(dialler, acceptor, &dialler_nonce, &acceptor_nonce);
        assert_eq!(derived, expected);
        assert_eq!(derived.len(), 6);
        assert!(derived.chars().all(|c| c.is_ascii_digit()));

        // Independent golden vectors verified against desktop `caskade-sync::pairing::code`
        // for `SecretKey::from_bytes(&[7u8; 32]).public()` =
        // `ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c`.
        assert_eq!(
            dialler.to_string(),
            "ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c"
        );
        assert_eq!(
            derive_code(dialler, dialler, &dialler_nonce, &acceptor_nonce),
            "657923"
        );
        let mut leading_zero_nonce = [0u8; 32];
        leading_zero_nonce[0] = 0x07;
        assert_eq!(
            derive_code(dialler, dialler, &leading_zero_nonce, &acceptor_nonce),
            "076443"
        );
        assert_eq!(
            hex_encode(&commitment(&dialler_nonce)),
            "64f79729b4fdb2857585666de74b933c5ddc42e2c25b6ab6db40935c0e2f32da"
        );

        // Role order is asymmetric: swapping dialler and acceptor changes the code.
        let swapped = derive_code(acceptor, dialler, &dialler_nonce, &acceptor_nonce);
        assert_ne!(swapped, derived);
        let swapped_both = derive_code(acceptor, dialler, &acceptor_nonce, &dialler_nonce);
        assert_ne!(swapped_both, derived);

        // Verify leading-zero padding on an input whose modulo-1_000_000 value < 100_000.
        let mut found_leading_zero = false;
        for byte in 0u8..=255 {
            let mut n = [0u8; 32];
            n[0] = byte;
            let c = derive_code(dialler, acceptor, &n, &acceptor_nonce);
            assert_eq!(c.len(), 6);
            if c.starts_with('0') {
                found_leading_zero = true;
                break;
            }
        }
        assert!(
            found_leading_zero,
            "expected at least one code with leading zero"
        );
    }

    #[test]
    fn commitment_uses_domain_separator_and_binds_nonce() {
        let nonce_a = [0x42u8; 32];
        let nonce_b = [0x43u8; 32];

        let mut raw_sha = Sha256::new();
        raw_sha.update(nonce_a);
        let raw_digest: [u8; 32] = raw_sha.finalize().into();

        let commit_a = commitment(&nonce_a);
        assert_ne!(
            commit_a, raw_digest,
            "must include caskade-pair-commit/1 domain"
        );
        assert_eq!(commit_a, commitment(&nonce_a));
        assert_ne!(commit_a, commitment(&nonce_b));
        assert_eq!(hex_encode(&commit_a).len(), 64);
    }

    #[test]
    fn wire_messages_match_desktop_json_schema() {
        let device = DeviceInfo {
            name: "Pixel".into(),
            kind: DeviceKind::Handheld,
            os: DeviceOs::Linux,
        };
        let commit_json = serde_json::to_string(&PairMessage::Commit {
            commitment: "aa".repeat(32),
            device: device.clone(),
        })
        .unwrap();
        assert!(commit_json.contains(r#""type":"commit""#));
        assert!(commit_json.contains(r#""commitment":""#));
        assert!(
            commit_json.contains(r#""device":{"name":"Pixel","kind":"handheld","os":"linux"}"#)
        );

        let nonce_json = serde_json::to_string(&PairMessage::Nonce {
            nonce: "bb".repeat(32),
            device,
        })
        .unwrap();
        assert!(nonce_json.contains(r#""type":"nonce""#));
        assert!(nonce_json.contains(r#""nonce":""#));

        let reveal_json = serde_json::to_string(&PairMessage::Reveal {
            nonce: "cc".repeat(32),
        })
        .unwrap();
        assert!(reveal_json.contains(r#""type":"reveal""#));

        let confirm_json = serde_json::to_string(&PairMessage::Confirm {
            grant: Grant::from_bytes([0x0f; 32]),
        })
        .unwrap();
        assert!(confirm_json.contains(r#""type":"confirm""#));
        assert!(confirm_json.contains(&"0f".repeat(32)));

        let cancel_json = serde_json::to_string(&PairMessage::Cancel).unwrap();
        assert_eq!(cancel_json, r#"{"type":"cancel"}"#);
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn loopback_mutual_confirmation_produces_identical_code_and_exchanges_grants() {
        let host = bind_loopback_acceptor().await;
        let host_addr = host.addr();
        let host_id = host.id();
        let host_info = DeviceInfo {
            name: "  Living room\u{7} TV \n".into(),
            kind: DeviceKind::Tv,
            os: DeviceOs::Linux,
        };

        let (host_code_tx, host_code_rx) = oneshot::channel::<String>();
        let (host_decide_tx, host_decide_rx) = oneshot::channel::<bool>();
        let host_task = tokio::spawn(async move {
            let (conn, writer, reader, _) = accept_pair_opening(&host).await;
            let pairing = CodePairing::begin(conn, writer, reader, host_id, &host_info)
                .await
                .expect("acceptor begin");
            host_code_tx.send(pairing.code().to_owned()).unwrap();
            let paired = pairing
                .finish(
                    async { host_decide_rx.await.unwrap_or(false) },
                    Grant::generate(),
                )
                .await
                .expect("acceptor finish");
            host.close().await;
            paired
        });

        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: "Companion Phone".into(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();
        let client_id = client.endpoint_id();

        let pairing = client.start_code_pairing(host_addr).await.unwrap();
        let host_code = host_code_rx.await.unwrap();

        assert_eq!(
            pairing.code(),
            host_code,
            "both sides must display identical 6-digit code"
        );
        assert_eq!(pairing.code().len(), 6);
        assert_eq!(pairing.peer_info().name, "Living room TV");
        assert_eq!(pairing.peer_info().kind, DeviceKind::Tv);

        // Client confirms first; pairing must not finish until host confirms too.
        let (client_decide_tx, client_decide_rx) = oneshot::channel::<bool>();
        let client_finish = tokio::spawn(pairing.finish(
            async { client_decide_rx.await.unwrap_or(false) },
            Grant::generate(),
        ));
        client_decide_tx.send(true).unwrap();
        tokio::time::sleep(Duration::from_millis(200)).await;
        assert!(
            !client_finish.is_finished(),
            "client must wait for peer confirmation"
        );

        host_decide_tx.send(true).unwrap();
        let client_paired = client_finish.await.unwrap().unwrap();
        let host_paired = host_task.await.unwrap();

        assert_eq!(client_paired.endpoint_id, host_id.to_string());
        assert_eq!(host_paired.endpoint_id, client_id);
        assert_eq!(client_paired.info.name, "Living room TV");
        assert_eq!(host_paired.info.name, "Companion Phone");
        assert_eq!(client_paired.grant_out, host_paired.grant_in);
        assert_eq!(host_paired.grant_out, client_paired.grant_in);
        assert_ne!(client_paired.grant_in, client_paired.grant_out);

        client.shutdown().await;
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn cancel_on_either_side_aborts_both_with_cancelled() {
        for cancel_on_acceptor in [true, false] {
            let host = bind_loopback_acceptor().await;
            let host_addr = host.addr();
            let host_id = host.id();
            let host_info = DeviceInfo {
                name: "Desktop".into(),
                kind: DeviceKind::Desktop,
                os: DeviceOs::Linux,
            };

            let (host_decide_tx, host_decide_rx) = oneshot::channel::<bool>();
            let host_task = tokio::spawn(async move {
                let (conn, writer, reader, _) = accept_pair_opening(&host).await;
                let pairing = CodePairing::begin(conn, writer, reader, host_id, &host_info)
                    .await
                    .unwrap();
                let res = pairing
                    .finish(
                        async { host_decide_rx.await.unwrap_or(false) },
                        Grant::generate(),
                    )
                    .await;
                host.close().await;
                res
            });

            let client = CompanionClient::bind_loopback(
                SecretKey::generate(),
                DeviceInfo {
                    name: "Phone".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            )
            .await
            .unwrap();

            let pairing = client.start_code_pairing(host_addr).await.unwrap();
            let (client_decide_tx, client_decide_rx) = oneshot::channel::<bool>();
            let client_finish = tokio::spawn(pairing.finish(
                async { client_decide_rx.await.unwrap_or(false) },
                Grant::generate(),
            ));

            if cancel_on_acceptor {
                client_decide_tx.send(true).unwrap();
                host_decide_tx.send(false).unwrap();
            } else {
                host_decide_tx.send(true).unwrap();
                client_decide_tx.send(false).unwrap();
            }

            let client_res = client_finish.await.unwrap();
            let host_res = host_task.await.unwrap();
            assert!(
                matches!(client_res, Err(ClientError::Cancelled)),
                "expected client Cancelled, got {client_res:?}"
            );
            assert!(
                matches!(host_res, Err(ClientError::Cancelled)),
                "expected host Cancelled, got {host_res:?}"
            );

            client.shutdown().await;
        }
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn tampered_commitment_fails_with_malformed() {
        let host = bind_loopback_acceptor().await;
        let host_addr = host.addr();
        let host_id = host.id();
        let host_info = DeviceInfo {
            name: "Desktop".into(),
            kind: DeviceKind::Desktop,
            os: DeviceOs::Linux,
        };

        let host_task = tokio::spawn(async move {
            let (conn, writer, reader, _) = accept_pair_opening(&host).await;
            let res = CodePairing::begin(conn, writer, reader, host_id, &host_info).await;
            host.close().await;
            res
        });

        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: "Attacker".into(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let (conn, mut writer, mut reader) = client
            .open_purpose(host_addr, Purpose::Pair, None)
            .await
            .unwrap();

        // Commit to nonce [0x11; 32], then reveal a DIFFERENT nonce [0x22; 32].
        writer
            .write(&PairMessage::Commit {
                commitment: hex_encode(&commitment(&[0x11u8; 32])),
                device: DeviceInfo {
                    name: "Attacker".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            })
            .await
            .unwrap();
        let nonce_msg: PairMessage = reader.read(MAX_PAIR_MESSAGE_BYTES).await.unwrap();
        assert!(matches!(nonce_msg, PairMessage::Nonce { .. }));
        writer
            .write(&PairMessage::Reveal {
                nonce: hex_encode(&[0x22u8; 32]),
            })
            .await
            .unwrap();

        let host_res = host_task.await.unwrap();
        assert!(
            matches!(host_res, Err(ClientError::Malformed)),
            "tampered reveal must fail with Malformed, got {host_res:?}"
        );

        writer.finish();
        conn.close(0u32.into(), b"done");
        client.shutdown().await;
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn decision_times_out_when_peer_never_decides() {
        let host = bind_loopback_acceptor().await;
        let host_addr = host.addr();
        let host_id = host.id();
        let host_info = DeviceInfo {
            name: "Silent Desktop".into(),
            kind: DeviceKind::Desktop,
            os: DeviceOs::Linux,
        };

        let (release_tx, release_rx) = oneshot::channel::<()>();
        let host_task = tokio::spawn(async move {
            let (conn, writer, reader, _) = accept_pair_opening(&host).await;
            let _pairing = CodePairing::begin(conn, writer, reader, host_id, &host_info)
                .await
                .unwrap();
            // Hold the stream open without sending Confirm or Cancel until released.
            let _ = release_rx.await;
            host.close().await;
        });

        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: "Phone".into(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let pairing = client.start_code_pairing(host_addr).await.unwrap();
        let res = pairing
            .finish_with_timeout(
                async { true },
                Grant::generate(),
                Duration::from_millis(150),
            )
            .await;
        assert!(
            matches!(res, Err(ClientError::TimedOut)),
            "expected TimedOut when peer never decides, got {res:?}"
        );

        let _ = release_tx.send(());
        host_task.await.unwrap();
        client.shutdown().await;
    }
}
