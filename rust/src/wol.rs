//! Wake-on-LAN magic packet sender and reachability poller for sleeping
//! household Caskade PCs.
//!
//! Mirrors desktop Caskade's `crates/caskade-core/src/remote_play/mod.rs`
//! Wake-on-LAN behaviour:
//! - Canonical lowercase wired + wireless MAC address parsing and deduplication.
//! - 102-byte magic packet (`6 × 0xFF` followed by `16 × MAC`).
//! - Local IPv4 interface broadcasts + `/24` fallback for known peer IPv4s +
//!   `255.255.255.255` across [`WAKE_PORTS`].
//! - Periodic magic-packet resending and reachability polling for up to
//!   [`WAKE_TIMEOUT`] (120 seconds) with cooperative cancellation.

#![forbid(unsafe_code)]

use std::fmt;
use std::future::Future;
use std::io;
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::time::Duration;

use tokio::net::UdpSocket;
use tokio::sync::watch;
use tokio::time::Instant;

/// Ports Moonlight and desktop Caskade send magic packets to: the standard
/// WoL ports (7, 9) plus the streaming ports a router may forward.
pub const WAKE_PORTS: [u16; 6] = [7, 9, 47998, 47999, 48000, 48010];

/// Maximum time to poll reachability after sending Wake-on-LAN packets.
pub const WAKE_TIMEOUT: Duration = Duration::from_secs(120);

/// Exact byte length of an IEEE Wake-on-LAN magic packet (`6 + 16 * 6`).
pub const MAGIC_PACKET_LEN: usize = 102;

/// Default interval between reachability probes while waiting for a PC to wake.
pub const DEFAULT_PROBE_INTERVAL: Duration = Duration::from_secs(2);

/// Default interval between periodic magic-packet resends while waiting.
pub const DEFAULT_RESEND_INTERVAL: Duration = Duration::from_secs(6);

/// Validated unicast 48-bit IEEE MAC address.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct MacAddress(pub [u8; 6]);

impl MacAddress {
    /// Parses a colon- or hyphen-separated MAC address string, rejecting
    /// malformed, all-zero, broadcast, and multicast addresses.
    pub fn parse(text: &str) -> Option<Self> {
        parse_mac(text)
    }

    /// Returns the raw 6-byte hardware address.
    pub const fn octets(self) -> [u8; 6] {
        self.0
    }

    /// Builds the 102-byte Wake-on-LAN magic packet for this MAC address.
    pub fn magic_packet(self) -> [u8; MAGIC_PACKET_LEN] {
        build_magic_packet(self.0)
    }

    /// Returns `true` when `octets` represents a valid unicast hardware MAC
    /// (neither all-zero, broadcast `ff:ff:ff:ff:ff:ff`, nor multicast).
    pub const fn is_valid_unicast(octets: [u8; 6]) -> bool {
        let all_zero = octets[0] == 0
            && octets[1] == 0
            && octets[2] == 0
            && octets[3] == 0
            && octets[4] == 0
            && octets[5] == 0;
        let all_ff = octets[0] == 0xff
            && octets[1] == 0xff
            && octets[2] == 0xff
            && octets[3] == 0xff
            && octets[4] == 0xff
            && octets[5] == 0xff;
        let is_multicast = (octets[0] & 0x01) != 0;
        !all_zero && !all_ff && !is_multicast
    }
}

impl fmt::Display for MacAddress {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let [a, b, c, d, e, g] = self.0;
        write!(f, "{a:02x}:{b:02x}:{c:02x}:{d:02x}:{e:02x}:{g:02x}")
    }
}

/// Parses a MAC address from `aa:bb:cc:dd:ee:ff` or `aa-bb-cc-dd-ee-ff`.
///
/// Rejects mixed separators, non-2-digit hex octets, all-zero
/// (`00:00:00:00:00:00`), broadcast (`ff:ff:ff:ff:ff:ff`), and multicast
/// addresses (least-significant bit of the first octet set).
pub fn parse_mac(text: &str) -> Option<MacAddress> {
    let trimmed = text.trim();
    let separator = if trimmed.contains(':') && !trimmed.contains('-') {
        ':'
    } else if trimmed.contains('-') && !trimmed.contains(':') {
        '-'
    } else {
        return None;
    };

    let mut octets = [0u8; 6];
    let mut parts = trimmed.split(separator);
    for slot in &mut octets {
        let part = parts.next()?;
        if part.len() != 2 || !part.bytes().all(|byte| byte.is_ascii_hexdigit()) {
            return None;
        }
        *slot = u8::from_str_radix(part, 16).ok()?;
    }
    if parts.next().is_some() {
        return None;
    }

    if !MacAddress::is_valid_unicast(octets) {
        return None;
    }

    Some(MacAddress(octets))
}

/// Parses, deduplicates, and sorts a list of raw MAC strings (for example a
/// desktop PC's wired and wireless interfaces).
pub fn normalise_macs<S: AsRef<str>>(raw_macs: &[S]) -> Vec<MacAddress> {
    let mut macs: Vec<MacAddress> = raw_macs
        .iter()
        .filter_map(|raw| parse_mac(raw.as_ref()))
        .collect();
    macs.sort();
    macs.dedup();
    macs
}

/// Parses, deduplicates, and formats MAC strings in canonical lowercase
/// `aa:bb:cc:dd:ee:ff` form.
pub fn format_mac_list<S: AsRef<str>>(raw_macs: &[S]) -> Vec<String> {
    normalise_macs(raw_macs)
        .into_iter()
        .map(|mac| mac.to_string())
        .collect()
}

/// Parses, deduplicates, and formats valid unicast MAC strings in canonical
/// lowercase `aa:bb:cc:dd:ee:ff` form while preserving the input order so the
/// host's preferred/first valid interface stays first.
pub fn format_mac_list_preserving_order<S: AsRef<str>>(raw_macs: &[S]) -> Vec<String> {
    let mut seen = Vec::with_capacity(raw_macs.len());
    let mut out = Vec::with_capacity(raw_macs.len());
    for raw in raw_macs {
        if let Some(mac) = parse_mac(raw.as_ref())
            && !seen.contains(&mac)
        {
            seen.push(mac);
            out.push(mac.to_string());
        }
    }
    out
}

/// This device's wired and wireless MAC addresses in canonical
/// `aa:bb:cc:dd:ee:ff` form, matching desktop Caskade's
/// `remote_play::local_macs`.
pub fn local_macs() -> Vec<String> {
    let raw: Vec<String> = netdev::get_interfaces()
        .into_iter()
        .filter(|interface| !interface.is_loopback())
        .filter(|interface| {
            matches!(
                interface.if_type,
                netdev::interface::types::InterfaceType::Ethernet
                    | netdev::interface::types::InterfaceType::Wireless80211
            )
        })
        .filter_map(|interface| interface.mac_addr)
        .map(|mac| mac.to_string())
        .collect();
    format_mac_list(&raw)
}

/// Builds a 102-byte Wake-on-LAN magic packet: six `0xFF` bytes followed by
/// sixteen repetitions of `mac`.
pub fn build_magic_packet(mac: [u8; 6]) -> [u8; MAGIC_PACKET_LEN] {
    let mut packet = [0xffu8; MAGIC_PACKET_LEN];
    for chunk in packet[6..].as_chunks_mut::<6>().0 {
        *chunk = mac;
    }
    packet
}

/// Computes the deduplicated list of IPv4 targets to send magic packets to:
/// local non-loopback interface broadcast addresses, `/24` directed-broadcast
/// fallbacks and direct addresses for known `peer_ips`, and `255.255.255.255`.
pub fn wake_targets(peer_ips: &[Ipv4Addr]) -> Vec<Ipv4Addr> {
    let local_broadcasts = network_broadcasts();
    wake_targets_with_broadcasts(&local_broadcasts, peer_ips)
}

/// Pure helper for [`wake_targets`] that accepts pre-enumerated local
/// interface broadcast addresses.
pub fn wake_targets_with_broadcasts(
    local_broadcasts: &[Ipv4Addr],
    peer_ips: &[Ipv4Addr],
) -> Vec<Ipv4Addr> {
    let mut targets = Vec::new();
    let mut push_unique = |addr: Ipv4Addr| {
        if !addr.is_unspecified() && !addr.is_multicast() && !targets.contains(&addr) {
            targets.push(addr);
        }
    };

    for &broadcast in local_broadcasts {
        if !broadcast.is_loopback() {
            push_unique(broadcast);
        }
    }

    for &peer in peer_ips {
        if peer.is_unspecified() || peer.is_multicast() {
            continue;
        }
        if !peer.is_loopback() {
            let [a, b, c, _] = peer.octets();
            push_unique(Ipv4Addr::new(a, b, c, 255));
        }
        push_unique(peer);
    }

    push_unique(Ipv4Addr::BROADCAST);
    targets
}

/// Broadcast addresses of every non-loopback IPv4 interface on this device.
fn network_broadcasts() -> Vec<Ipv4Addr> {
    let mut broadcasts: Vec<Ipv4Addr> = netdev::get_interfaces()
        .iter()
        .filter(|interface| !interface.is_loopback())
        .flat_map(|interface| interface.ipv4.iter().map(|net| net.broadcast()))
        .collect();
    broadcasts.sort();
    broadcasts.dedup();
    broadcasts
}

/// Sends 102-byte magic packets for every MAC in `macs` to every
/// `(target, port)` pair via a broadcast-enabled UDP socket.
///
/// Returns the number of magic packets successfully handed to the OS socket.
/// Fails with `InvalidInput` if `macs`, `targets`, or `ports` is empty, or
/// with the last socket error if zero packets could be sent.
pub async fn send_magic_packets(
    macs: &[[u8; 6]],
    targets: &[Ipv4Addr],
    ports: &[u16],
) -> io::Result<usize> {
    if macs.is_empty() || targets.is_empty() || ports.is_empty() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "Wake-on-LAN requires at least one MAC address, target address, and port",
        ));
    }

    let socket = UdpSocket::bind(SocketAddr::new(IpAddr::V4(Ipv4Addr::UNSPECIFIED), 0)).await?;
    socket.set_broadcast(true)?;

    let mut sent = 0usize;
    let mut last_error: Option<io::Error> = None;

    for &mac in macs {
        let packet = build_magic_packet(mac);
        for &target in targets {
            for &port in ports {
                let destination = SocketAddr::new(IpAddr::V4(target), port);
                match socket.send_to(&packet, destination).await {
                    Ok(bytes) if bytes == MAGIC_PACKET_LEN => sent += 1,
                    Ok(_) => {}
                    Err(error) => last_error = Some(error),
                }
            }
        }
    }

    if sent > 0 {
        Ok(sent)
    } else {
        Err(last_error.unwrap_or_else(|| io::Error::other("the wake-up message couldn't be sent")))
    }
}

/// Result of a [`wake_and_wait`] Wake-on-LAN attempt.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WakeOutcome {
    /// The target device responded to the reachability probe.
    Awake,
    /// The caller cancelled the wake attempt via the cancellation channel.
    Cancelled,
    /// The timeout expired without the target device becoming reachable.
    TimedOut,
}

/// Timing configuration for [`wake_and_wait`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WakeOptions {
    pub timeout: Duration,
    pub probe_interval: Duration,
    pub resend_interval: Duration,
}

impl Default for WakeOptions {
    fn default() -> Self {
        Self {
            timeout: WAKE_TIMEOUT,
            probe_interval: DEFAULT_PROBE_INTERVAL,
            resend_interval: DEFAULT_RESEND_INTERVAL,
        }
    }
}

/// Sends magic packets immediately (and re-sends periodically) while polling
/// `is_reachable` until the host wakes, `cancel` becomes `true`, or
/// `options.timeout` expires.
pub async fn wake_and_wait<F, Fut>(
    macs: &[[u8; 6]],
    targets: &[Ipv4Addr],
    ports: &[u16],
    options: WakeOptions,
    mut cancel: watch::Receiver<bool>,
    mut is_reachable: F,
) -> io::Result<WakeOutcome>
where
    F: FnMut() -> Fut,
    Fut: Future<Output = bool>,
{
    if *cancel.borrow() {
        return Ok(WakeOutcome::Cancelled);
    }

    send_magic_packets(macs, targets, ports).await?;

    let deadline = Instant::now() + options.timeout;
    let mut last_sent = Instant::now();

    loop {
        if *cancel.borrow() {
            return Ok(WakeOutcome::Cancelled);
        }

        let remaining = deadline.saturating_duration_since(Instant::now());
        let reached = tokio::select! {
            biased;
            () = wait_cancelled(&mut cancel) => return Ok(WakeOutcome::Cancelled),
            reached = is_reachable() => reached,
            () = tokio::time::sleep(remaining) => return Ok(WakeOutcome::TimedOut),
        };

        if reached {
            return Ok(WakeOutcome::Awake);
        }

        let now = Instant::now();
        if now >= deadline {
            return Ok(WakeOutcome::TimedOut);
        }

        let wait_duration = options
            .probe_interval
            .min(deadline.saturating_duration_since(now));

        tokio::select! {
            biased;
            () = wait_cancelled(&mut cancel) => return Ok(WakeOutcome::Cancelled),
            () = tokio::time::sleep(wait_duration) => {}
        }

        let now = Instant::now();
        if now >= deadline {
            return Ok(WakeOutcome::TimedOut);
        }

        if !options.resend_interval.is_zero()
            && now.saturating_duration_since(last_sent) >= options.resend_interval
        {
            let _ = send_magic_packets(macs, targets, ports).await;
            last_sent = now;
        }
    }
}

async fn wait_cancelled(rx: &mut watch::Receiver<bool>) {
    if *rx.borrow() {
        return;
    }
    while rx.changed().await.is_ok() {
        if *rx.borrow() {
            return;
        }
    }
    std::future::pending::<()>().await;
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicUsize, Ordering};

    use super::*;

    #[test]
    fn wake_ports_match_desktop_caskade() {
        assert_eq!(WAKE_PORTS, [7, 9, 47998, 47999, 48000, 48010]);
        assert_eq!(WAKE_TIMEOUT, Duration::from_secs(120));
        assert_eq!(MAGIC_PACKET_LEN, 102);
    }

    #[test]
    fn magic_packet_is_six_ffs_and_sixteen_mac_repetitions() {
        let mac = parse_mac("a0:B1:c2:d3:e4:f5").expect("valid unicast MAC");
        assert_eq!(mac.octets(), [0xa0, 0xb1, 0xc2, 0xd3, 0xe4, 0xf5]);
        assert_eq!(mac.to_string(), "a0:b1:c2:d3:e4:f5");

        let packet = build_magic_packet(mac.octets());
        assert_eq!(packet.len(), 102);
        assert_eq!(&packet[..6], &[0xff; 6]);
        for i in 0..16 {
            let start = 6 + i * 6;
            assert_eq!(&packet[start..start + 6], &mac.octets());
        }
        assert_eq!(mac.magic_packet(), packet);
    }

    #[test]
    fn parse_mac_accepts_colon_and_dash_and_rejects_invalid_addresses() {
        let expected = MacAddress([0xa0, 0xb1, 0xc2, 0xd3, 0xe4, 0xf5]);
        assert_eq!(parse_mac("a0:b1:c2:d3:e4:f5"), Some(expected));
        assert_eq!(parse_mac("A0-B1-C2-D3-E4-F5"), Some(expected));
        assert_eq!(parse_mac("  a0:B1:c2:D3:e4:F5  "), Some(expected));

        // Reject malformed, mixed-separator, all-zero, broadcast, and multicast MACs.
        for invalid in [
            "",
            "nope",
            "a0:b1:c2:d3:e4",
            "a0:b1:c2:d3:e4:f5:00",
            "a0:b1-c2:d3:e4:f5",
            "a0b1c2d3e4f5",
            "a:b:c:d:e:f",
            "+0:b1:c2:d3:e4:f5",
            "gg:b1:c2:d3:e4:f5",
            "00:00:00:00:00:00",
            "ff:ff:ff:ff:ff:ff",
            "FF-FF-FF-FF-FF-FF",
            "01:00:5e:00:00:01",
            "33:33:00:00:00:01",
        ] {
            assert_eq!(parse_mac(invalid), None, "expected None for {invalid:?}");
        }
    }

    #[test]
    fn format_mac_list_normalises_and_deduplicates_wired_and_wireless() {
        let formatted = format_mac_list(&[
            "D8-BB-C1-42-10-AA",
            "00:00:00:00:00:00",
            "7c:5a:1c:90:22:04",
            "d8:bb:c1:42:10:aa",
            "ff:ff:ff:ff:ff:ff",
            "01:00:5e:00:00:fb",
        ]);
        assert_eq!(formatted, vec!["7c:5a:1c:90:22:04", "d8:bb:c1:42:10:aa"]);
    }

    #[test]
    fn wake_targets_includes_interface_broadcasts_slash24_fallback_and_global_broadcast() {
        let targets = wake_targets_with_broadcasts(
            &[Ipv4Addr::new(192, 168, 77, 255)],
            &[
                Ipv4Addr::new(192, 168, 77, 12),
                Ipv4Addr::new(10, 0, 5, 42),
                Ipv4Addr::UNSPECIFIED,
            ],
        );

        assert!(targets.contains(&Ipv4Addr::new(192, 168, 77, 255)));
        assert!(targets.contains(&Ipv4Addr::new(192, 168, 77, 12)));
        assert!(targets.contains(&Ipv4Addr::new(10, 0, 5, 255)));
        assert!(targets.contains(&Ipv4Addr::new(10, 0, 5, 42)));
        assert!(targets.contains(&Ipv4Addr::BROADCAST));
        assert!(!targets.contains(&Ipv4Addr::UNSPECIFIED));

        // Ensure deduplication.
        let mut unique = targets.clone();
        unique.sort();
        unique.dedup();
        assert_eq!(unique.len(), targets.len());
    }

    #[tokio::test]
    async fn send_magic_packets_delivers_exact_102_byte_payload_over_loopback() {
        let receiver = UdpSocket::bind(SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), 0))
            .await
            .expect("bind loopback UDP receiver");
        let port = receiver.local_addr().expect("receiver addr").port();

        let mac = parse_mac("d8:bb:c1:42:10:aa").expect("valid MAC").octets();
        let expected_packet = build_magic_packet(mac);

        let sent = send_magic_packets(&[mac], &[Ipv4Addr::LOCALHOST], &[port])
            .await
            .expect("send magic packet over loopback");
        assert_eq!(sent, 1);

        let mut buf = [0u8; 256];
        let (len, _from) =
            tokio::time::timeout(Duration::from_secs(2), receiver.recv_from(&mut buf))
                .await
                .expect("receive before timeout")
                .expect("recv_from succeeds");

        assert_eq!(len, MAGIC_PACKET_LEN);
        assert_eq!(&buf[..len], &expected_packet);
    }

    #[tokio::test]
    async fn send_magic_packets_rejects_empty_inputs() {
        let mac = [0xa0, 0xb1, 0xc2, 0xd3, 0xe4, 0xf5];
        let err = send_magic_packets(&[], &[Ipv4Addr::LOCALHOST], &[9])
            .await
            .expect_err("empty MAC list must fail");
        assert_eq!(err.kind(), io::ErrorKind::InvalidInput);

        let err = send_magic_packets(&[mac], &[], &[9])
            .await
            .expect_err("empty target list must fail");
        assert_eq!(err.kind(), io::ErrorKind::InvalidInput);

        let err = send_magic_packets(&[mac], &[Ipv4Addr::LOCALHOST], &[])
            .await
            .expect_err("empty port list must fail");
        assert_eq!(err.kind(), io::ErrorKind::InvalidInput);
    }

    #[tokio::test]
    async fn wake_and_wait_returns_awake_and_resends_until_probe_succeeds() {
        let receiver = UdpSocket::bind(SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), 0))
            .await
            .expect("bind loopback UDP receiver");
        let port = receiver.local_addr().expect("receiver addr").port();
        let mac = parse_mac("7c:5a:1c:90:22:04").expect("valid MAC").octets();

        let (_cancel_tx, cancel_rx) = watch::channel(false);
        let probes = Arc::new(AtomicUsize::new(0));
        let probes_clone = Arc::clone(&probes);

        let outcome = wake_and_wait(
            &[mac],
            &[Ipv4Addr::LOCALHOST],
            &[port],
            WakeOptions {
                timeout: Duration::from_secs(2),
                probe_interval: Duration::from_millis(20),
                resend_interval: Duration::from_millis(30),
            },
            cancel_rx,
            move || {
                let count = probes_clone.fetch_add(1, Ordering::SeqCst) + 1;
                async move { count >= 3 }
            },
        )
        .await
        .expect("wake_and_wait succeeds");

        assert_eq!(outcome, WakeOutcome::Awake);
        assert!(probes.load(Ordering::SeqCst) >= 3);

        // At least the initial packet + one resend arrived on loopback.
        let expected = build_magic_packet(mac);
        let mut received = 0usize;
        let mut buf = [0u8; 256];
        while let Ok(Ok((len, _))) =
            tokio::time::timeout(Duration::from_millis(50), receiver.recv_from(&mut buf)).await
        {
            assert_eq!(len, MAGIC_PACKET_LEN);
            assert_eq!(&buf[..len], &expected);
            received += 1;
        }
        assert!(
            received >= 2,
            "expected initial + resend packet, got {received}"
        );
    }

    #[tokio::test]
    async fn wake_and_wait_stops_promptly_on_cancellation() {
        let receiver = UdpSocket::bind(SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), 0))
            .await
            .expect("bind loopback UDP receiver");
        let port = receiver.local_addr().expect("receiver addr").port();
        let mac = parse_mac("d8:bb:c1:42:10:aa").expect("valid MAC").octets();

        let (cancel_tx, cancel_rx) = watch::channel(false);
        let cancel_task = tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(40)).await;
            let _ = cancel_tx.send(true);
        });

        let started = Instant::now();
        let outcome = wake_and_wait(
            &[mac],
            &[Ipv4Addr::LOCALHOST],
            &[port],
            WakeOptions {
                timeout: Duration::from_secs(10),
                probe_interval: Duration::from_secs(5),
                resend_interval: Duration::from_secs(5),
            },
            cancel_rx,
            || async { false },
        )
        .await
        .expect("wake_and_wait handles cancellation cleanly");

        cancel_task.await.expect("cancel task finishes");
        assert_eq!(outcome, WakeOutcome::Cancelled);
        assert!(
            started.elapsed() < Duration::from_secs(1),
            "cancellation took too long: {:?}",
            started.elapsed()
        );
    }

    #[tokio::test]
    async fn wake_and_wait_returns_timed_out_when_timeout_expires() {
        let receiver = UdpSocket::bind(SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), 0))
            .await
            .expect("bind loopback UDP receiver");
        let port = receiver.local_addr().expect("receiver addr").port();
        let mac = parse_mac("d8:bb:c1:42:10:aa").expect("valid MAC").octets();

        let (_cancel_tx, cancel_rx) = watch::channel(false);
        let outcome = wake_and_wait(
            &[mac],
            &[Ipv4Addr::LOCALHOST],
            &[port],
            WakeOptions {
                timeout: Duration::from_millis(80),
                probe_interval: Duration::from_millis(20),
                resend_interval: Duration::from_millis(50),
            },
            cancel_rx,
            || async { false },
        )
        .await
        .expect("wake_and_wait returns TimedOut cleanly");

        assert_eq!(outcome, WakeOutcome::TimedOut);
    }
}
