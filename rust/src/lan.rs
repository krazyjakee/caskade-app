//! Local network mDNS discovery (`_caskade._udp`) compatible with desktop
//! Caskade's `crates/caskade-sync/src/lan.rs` and `src/device.rs`.
//!
//! Uses `iroh-mdns-address-lookup` (`0.4.0`) under Caskade's own service name
//! (`SERVICE = "caskade"`) and attaches it to the `iroh::Endpoint` as an
//! address lookup so dialling nearby devices by `EndpointId` resolves their
//! local LAN addresses automatically.
//!
//! Device metadata (`DeviceInfo`) is encoded using desktop Caskade's exact v1
//! compact JSON wire form (`{"v":1,"n":...,"k":...,"o":...}`) and placed only
//! into the mDNS announcement — never into the endpoint's own `UserData`, so
//! internet DNS lookups never see the device name.

#![forbid(unsafe_code)]

use std::borrow::Cow;
use std::collections::BTreeMap;
use std::net::SocketAddr;
use std::sync::{Arc, Mutex};

use flutter_rust_bridge::frb;
use futures_util::StreamExt as _;
use iroh::address_lookup::{AddressLookup, EndpointData, Error as LookupError, Item, UserData};
use iroh::{Endpoint, EndpointId};
use iroh_mdns_address_lookup::{DiscoveryEvent, MdnsAddressLookup};
use n0_future::boxed::BoxStream;
use n0_future::task::AbortOnDropHandle;
use serde::{Deserialize, Serialize};
use tokio::sync::{broadcast, watch};

use crate::client::ClientError;
use crate::pairing::clean_name;
use crate::protocol::{DeviceInfo, DeviceKind, DeviceOs};

/// The mDNS service name Caskade devices announce under (`_caskade._udp`).
pub const SERVICE: &str = "caskade";

/// Capacity of the nearby discovery broadcast channel.
const EVENT_CHANNEL_CAPACITY: usize = 64;

/// Compact v1 wire announcement matching `crates/caskade-sync/src/device.rs`
/// byte for byte so it fits within mDNS's 245-byte `UserData` limit.
#[derive(Serialize, Deserialize)]
struct Announcement<'a> {
    v: u8,
    n: Cow<'a, str>,
    k: DeviceKind,
    o: DeviceOs,
}

impl DeviceInfo {
    /// Encodes this device's metadata into Caskade's v1 mDNS `UserData` JSON.
    ///
    /// Shortens the cleaned device name if JSON escaping would exceed
    /// `UserData::MAX_LENGTH` (245 bytes), matching `caskade-sync`.
    #[frb(ignore)]
    pub fn to_user_data(&self) -> UserData {
        let mut name = clean_name(&self.name);
        loop {
            let text = serde_json::to_string(&Announcement {
                v: 1,
                n: Cow::Borrowed(name.as_str()),
                k: self.kind,
                o: self.os,
            })
            .unwrap_or_default();
            if let Ok(data) = UserData::try_from(text) {
                return data;
            }
            if name.pop().is_none() {
                return UserData::try_from(
                    r#"{"v":1,"n":"","k":"handheld","o":"linux"}"#.to_owned(),
                )
                .expect("minimal v1 announcement fits within UserData::MAX_LENGTH");
            }
        }
    }

    /// Decodes a peer's v1 mDNS `UserData` announcement; returns `None` for
    /// malformed JSON, unknown versions, or non-Caskade announcements.
    #[frb(ignore)]
    pub fn from_user_data(data: &UserData) -> Option<Self> {
        LanDiscovery::decode_announcement(data.as_ref())
    }
}

/// A Caskade device announcing itself on the local network over mDNS.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NearbyDevice {
    pub endpoint_id: EndpointId,
    pub info: DeviceInfo,
    /// Its socket addresses announced on this network.
    pub addrs: Vec<SocketAddr>,
}

/// Incremental change to the set of nearby Caskade devices on the LAN.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NearbyEvent {
    Found(NearbyDevice),
    Lost(String),
}

/// Thread-safe state machine tracking nearby LAN announcements and broadcasting
/// incremental [`NearbyEvent`] updates.
#[derive(Debug)]
pub(crate) struct NearbyTracker {
    own: EndpointId,
    nearby: Mutex<BTreeMap<EndpointId, NearbyDevice>>,
    events: broadcast::Sender<NearbyEvent>,
}

impl NearbyTracker {
    pub(crate) fn new(own: EndpointId) -> Self {
        let (events, _) = broadcast::channel(EVENT_CHANNEL_CAPACITY);
        Self {
            own,
            nearby: Mutex::new(BTreeMap::new()),
            events,
        }
    }

    /// Applies an mDNS discovery announcement, ignoring self-announcements,
    /// non-Caskade user data, and unchanged re-announcements.
    pub(crate) fn record_discovered(
        &self,
        endpoint_id: EndpointId,
        user_data: Option<&UserData>,
        addrs: Vec<SocketAddr>,
    ) -> Option<NearbyEvent> {
        if endpoint_id == self.own {
            return None;
        }
        let info = user_data.and_then(DeviceInfo::from_user_data)?;
        let found = NearbyDevice {
            endpoint_id,
            info,
            addrs,
        };
        let mut list = self.nearby.lock().unwrap_or_else(|e| e.into_inner());
        if list.get(&endpoint_id) == Some(&found) {
            return None;
        }
        list.insert(endpoint_id, found.clone());
        drop(list);

        let event = NearbyEvent::Found(found);
        let _ = self.events.send(event.clone());
        Some(event)
    }

    /// Applies an mDNS expiry, broadcasting [`NearbyEvent::Lost`] only when the
    /// peer was previously tracked.
    pub(crate) fn record_expired(&self, endpoint_id: EndpointId) -> Option<NearbyEvent> {
        let mut list = self.nearby.lock().unwrap_or_else(|e| e.into_inner());
        list.remove(&endpoint_id)?;
        drop(list);

        let event = NearbyEvent::Lost(endpoint_id.to_string());
        let _ = self.events.send(event.clone());
        Some(event)
    }

    pub(crate) fn nearby(&self) -> Vec<NearbyDevice> {
        let list = self.nearby.lock().unwrap_or_else(|e| e.into_inner());
        list.values().cloned().collect()
    }

    pub(crate) fn subscribe(&self) -> broadcast::Receiver<NearbyEvent> {
        self.events.subscribe()
    }

    /// Subscribes before reading the current snapshot so no [`NearbyEvent`]
    /// emitted concurrently can be missed between snapshot and stream.
    pub(crate) fn snapshot_and_subscribe(
        &self,
    ) -> (Vec<NearbyDevice>, broadcast::Receiver<NearbyEvent>) {
        let list = self.nearby.lock().unwrap_or_else(|e| e.into_inner());
        let rx = self.events.subscribe();
        let snapshot = list.values().cloned().collect();
        (snapshot, rx)
    }
}

/// mDNS LAN discovery attached to one `iroh::Endpoint`.
#[derive(Debug, Clone)]
pub struct LanDiscovery {
    lookup: Option<Arc<Announcing>>,
    tracker: Arc<NearbyTracker>,
    shutdown: watch::Sender<bool>,
    task: Arc<Mutex<Option<AbortOnDropHandle<()>>>>,
}

impl LanDiscovery {
    /// Decodes a raw v1 Caskade mDNS announcement JSON payload.
    ///
    /// Returns `None` for non-v1 versions, unknown device kinds/OS values, or
    /// malformed JSON.
    pub fn decode_announcement(raw: &str) -> Option<DeviceInfo> {
        let announcement: Announcement<'_> = serde_json::from_str(raw).ok()?;
        (announcement.v == 1).then(|| DeviceInfo {
            name: clean_name(&announcement.n),
            kind: announcement.k,
            os: announcement.o,
        })
    }

    /// Starts mDNS under `service` (`_caskade._udp`) on `endpoint`, announcing
    /// `info` and registering the lookup on `endpoint.address_lookup()`.
    pub async fn start(
        endpoint: &Endpoint,
        service: &str,
        info: DeviceInfo,
    ) -> Result<Self, ClientError> {
        let mdns = MdnsAddressLookup::builder()
            .service_name(service)
            .build(endpoint.id())
            .map_err(|error| ClientError::Transport(error.to_string()))?;
        let mut discovered = mdns.subscribe().await;
        let lookup = Arc::new(Announcing {
            mdns,
            state: Mutex::new(Published { info, last: None }),
        });
        endpoint
            .address_lookup()
            .map_err(|error| ClientError::Transport(error.to_string()))?
            .add(lookup.clone());

        let tracker = Arc::new(NearbyTracker::new(endpoint.id()));
        let (shutdown, _) = watch::channel(false);
        let task_tracker = tracker.clone();
        let task = n0_future::task::spawn(async move {
            while let Some(event) = discovered.next().await {
                match event {
                    DiscoveryEvent::Discovered { endpoint_info, .. } => {
                        let id = endpoint_info.endpoint_id;
                        let addrs: Vec<SocketAddr> = endpoint_info.ip_addrs().copied().collect();
                        task_tracker.record_discovered(id, endpoint_info.user_data(), addrs);
                    }
                    DiscoveryEvent::Expired { endpoint_id } => {
                        task_tracker.record_expired(endpoint_id);
                    }
                    _ => {}
                }
            }
        });

        Ok(Self {
            lookup: Some(lookup),
            tracker,
            shutdown,
            task: Arc::new(Mutex::new(Some(AbortOnDropHandle::new(task)))),
        })
    }

    /// Creates an in-memory [`LanDiscovery`] with no network sockets for unit
    /// and integration tests.
    #[cfg(test)]
    pub(crate) fn for_testing(own: EndpointId) -> Self {
        let (shutdown, _) = watch::channel(false);
        Self {
            lookup: None,
            tracker: Arc::new(NearbyTracker::new(own)),
            shutdown,
            task: Arc::new(Mutex::new(None)),
        }
    }

    /// Returns the Caskade devices currently announcing themselves on the LAN.
    pub fn nearby(&self) -> Vec<NearbyDevice> {
        self.tracker.nearby()
    }

    /// Subscribes to incremental nearby additions and removals.
    pub fn subscribe(&self) -> broadcast::Receiver<NearbyEvent> {
        self.tracker.subscribe()
    }

    /// Atomically returns the current nearby list and a live event receiver so
    /// no transitions can be missed between snapshot and stream.
    pub fn snapshot_and_subscribe(&self) -> (Vec<NearbyDevice>, broadcast::Receiver<NearbyEvent>) {
        self.tracker.snapshot_and_subscribe()
    }

    /// Subscribes to shutdown notifications so streaming listeners exit cleanly
    /// when the companion client closes.
    pub fn subscribe_shutdown(&self) -> watch::Receiver<bool> {
        self.shutdown.subscribe()
    }

    /// Re-announces updated device info (for example after renaming this phone).
    pub fn announce(&self, info: DeviceInfo) {
        if let Some(lookup) = &self.lookup {
            lookup.announce(info);
        }
    }

    /// Signals subscribers to stop and aborts the background mDNS listener.
    pub fn stop(&self) {
        let _ = self.shutdown.send(true);
        let mut guard = self.task.lock().unwrap_or_else(|e| e.into_inner());
        guard.take();
    }

    #[cfg(test)]
    pub(crate) fn inject_discovered(
        &self,
        endpoint_id: EndpointId,
        user_data: Option<&UserData>,
        addrs: Vec<SocketAddr>,
    ) -> Option<NearbyEvent> {
        self.tracker
            .record_discovered(endpoint_id, user_data, addrs)
    }

    #[cfg(test)]
    pub(crate) fn inject_expired(&self, endpoint_id: EndpointId) -> Option<NearbyEvent> {
        self.tracker.record_expired(endpoint_id)
    }
}

#[derive(Debug)]
struct Published {
    info: DeviceInfo,
    last: Option<EndpointData>,
}

/// Wraps `MdnsAddressLookup` to inject Caskade's `DeviceInfo` user data into
/// mDNS announcements only, leaving the endpoint's own DNS record clean.
#[derive(Debug)]
struct Announcing {
    mdns: MdnsAddressLookup,
    state: Mutex<Published>,
}

impl Announcing {
    fn announce(&self, info: DeviceInfo) {
        let data = {
            let mut state = self.state.lock().unwrap_or_else(|e| e.into_inner());
            state.info = info;
            state.last.clone()
        };
        if let Some(data) = data {
            self.publish(&data);
        }
    }
}

impl AddressLookup for Announcing {
    fn publish(&self, data: &EndpointData) {
        let announced = {
            let mut state = self.state.lock().unwrap_or_else(|e| e.into_inner());
            state.last = Some(data.clone());
            data.clone().with_user_data(state.info.to_user_data())
        };
        self.mdns.publish(&announced);
    }

    fn resolve(&self, id: EndpointId) -> Option<BoxStream<Result<Item, LookupError>>> {
        self.mdns.resolve(id)
    }
}

#[cfg(test)]
mod tests {
    use iroh::SecretKey;

    use super::*;

    fn test_id(seed: u8) -> EndpointId {
        SecretKey::from_bytes(&[seed; 32]).public()
    }

    #[test]
    fn service_name_matches_desktop_caskade() {
        assert_eq!(SERVICE, "caskade");
    }

    #[test]
    fn announcement_matches_desktop_v1_json_byte_for_byte() {
        let info = DeviceInfo {
            name: "Living room".into(),
            kind: DeviceKind::Tv,
            os: DeviceOs::Linux,
        };
        let data = info.to_user_data();
        assert_eq!(
            data.as_ref(),
            r#"{"v":1,"n":"Living room","k":"tv","o":"linux"}"#
        );
        assert_eq!(DeviceInfo::from_user_data(&data), Some(info));
    }

    #[test]
    fn all_device_kinds_and_operating_systems_round_trip() {
        let kinds = [
            (DeviceKind::Desktop, "desktop"),
            (DeviceKind::Laptop, "laptop"),
            (DeviceKind::Handheld, "handheld"),
            (DeviceKind::Tv, "tv"),
        ];
        let oses = [
            (DeviceOs::Linux, "linux"),
            (DeviceOs::Windows, "windows"),
            (DeviceOs::Mac, "mac"),
        ];

        for (kind, kind_wire) in kinds {
            for (os, os_wire) in oses {
                let info = DeviceInfo {
                    name: "Den PC".into(),
                    kind,
                    os,
                };
                let encoded = info.to_user_data();
                let expected =
                    format!(r#"{{"v":1,"n":"Den PC","k":"{kind_wire}","o":"{os_wire}"}}"#);
                assert_eq!(encoded.as_ref(), expected);
                assert_eq!(DeviceInfo::from_user_data(&encoded), Some(info));
            }
        }
    }

    #[test]
    fn long_and_escaped_names_truncate_to_fit_user_data_limit() {
        let info = DeviceInfo {
            name: "\"".repeat(200),
            kind: DeviceKind::Desktop,
            os: DeviceOs::Windows,
        };
        let data = info.to_user_data();
        assert!(data.as_ref().len() <= UserData::MAX_LENGTH);
        let decoded = DeviceInfo::from_user_data(&data).expect("decode truncated announcement");
        assert!(decoded.name.chars().all(|c| c == '"'));
        assert!(!decoded.name.is_empty());
        assert_eq!(decoded.kind, DeviceKind::Desktop);
        assert_eq!(decoded.os, DeviceOs::Windows);
    }

    #[test]
    fn decoded_names_are_sanitised() {
        let raw = r#"{"v":1,"n":"  Den\u0007  PC \n","k":"desktop","o":"windows"}"#;
        let decoded = LanDiscovery::decode_announcement(raw).expect("valid v1 announcement");
        assert_eq!(decoded.name, "Den  PC");
        assert_eq!(decoded.kind, DeviceKind::Desktop);
        assert_eq!(decoded.os, DeviceOs::Windows);
    }

    #[test]
    fn malformed_and_unknown_version_announcements_are_rejected() {
        let cases = [
            "",
            "hello",
            "{}",
            r#"{"v":0,"n":"Desk","k":"desktop","o":"linux"}"#,
            r#"{"v":2,"n":"Desk","k":"desktop","o":"mac"}"#,
            r#"{"v":1,"n":"Desk","k":"phone","o":"linux"}"#,
            r#"{"v":1,"n":"Desk","k":"desktop","o":"ios"}"#,
            r#"{"v":1,"name":"Desk","kind":"desktop","os":"linux"}"#,
            r#"{"v":1,"k":"desktop","o":"linux"}"#,
        ];

        for raw in cases {
            assert_eq!(
                LanDiscovery::decode_announcement(raw),
                None,
                "expected rejection for payload: {raw}"
            );
        }
    }

    #[tokio::test]
    async fn tracker_filters_self_and_streams_found_updates_and_lost_events() {
        let own = test_id(1);
        let peer_a = test_id(2);
        let peer_b = test_id(3);

        let lan = LanDiscovery::for_testing(own);
        let mut rx = lan.subscribe();

        let self_data = DeviceInfo {
            name: "This Phone".into(),
            kind: DeviceKind::Handheld,
            os: DeviceOs::Linux,
        }
        .to_user_data();
        let addr_a: SocketAddr = "192.168.1.20:4100".parse().unwrap();
        let addr_a2: SocketAddr = "192.168.1.21:4100".parse().unwrap();

        // Self-announcements must be ignored.
        assert!(
            lan.inject_discovered(own, Some(&self_data), vec![addr_a])
                .is_none()
        );
        assert!(lan.nearby().is_empty());

        // Missing or non-Caskade user data must be ignored.
        assert!(lan.inject_discovered(peer_a, None, vec![addr_a]).is_none());
        let bogus = UserData::try_from("not-caskade".to_owned()).unwrap();
        assert!(
            lan.inject_discovered(peer_a, Some(&bogus), vec![addr_a])
                .is_none()
        );
        assert!(lan.nearby().is_empty());

        // First valid discovery emits Found and populates nearby().
        let desktop_info = DeviceInfo {
            name: "Living room TV".into(),
            kind: DeviceKind::Tv,
            os: DeviceOs::Linux,
        };
        let desktop_data = desktop_info.to_user_data();
        let first = lan
            .inject_discovered(peer_a, Some(&desktop_data), vec![addr_a])
            .expect("first discovery should emit Found");
        assert_eq!(
            first,
            NearbyEvent::Found(NearbyDevice {
                endpoint_id: peer_a,
                info: desktop_info.clone(),
                addrs: vec![addr_a],
            })
        );
        assert_eq!(rx.recv().await.unwrap(), first);
        assert_eq!(lan.nearby().len(), 1);

        // Identical re-announcement is deduplicated.
        assert!(
            lan.inject_discovered(peer_a, Some(&desktop_data), vec![addr_a])
                .is_none()
        );

        // Changed addresses or renamed host re-emits Found with updated fields.
        let renamed_info = DeviceInfo {
            name: "Cinema TV".into(),
            kind: DeviceKind::Tv,
            os: DeviceOs::Linux,
        };
        let renamed_data = renamed_info.to_user_data();
        let updated = lan
            .inject_discovered(peer_a, Some(&renamed_data), vec![addr_a2])
            .expect("updated announcement should emit Found");
        assert_eq!(
            updated,
            NearbyEvent::Found(NearbyDevice {
                endpoint_id: peer_a,
                info: renamed_info.clone(),
                addrs: vec![addr_a2],
            })
        );
        assert_eq!(rx.recv().await.unwrap(), updated);

        // Snapshot + subscribe returns current peer and streams subsequent changes.
        let (snapshot, mut rx2) = lan.snapshot_and_subscribe();
        assert_eq!(snapshot.len(), 1);
        assert_eq!(snapshot[0].endpoint_id, peer_a);
        assert_eq!(snapshot[0].info, renamed_info);

        // Expiring an unknown peer emits nothing.
        assert!(lan.inject_expired(peer_b).is_none());

        // Expiring a known peer removes it and broadcasts Lost.
        let lost = lan
            .inject_expired(peer_a)
            .expect("expiring tracked peer should emit Lost");
        assert_eq!(lost, NearbyEvent::Lost(peer_a.to_string()));
        assert_eq!(rx.recv().await.unwrap(), lost);
        assert_eq!(rx2.recv().await.unwrap(), lost);
        assert!(lan.nearby().is_empty());

        // Stopping flips shutdown watch to true.
        let mut shutdown_rx = lan.subscribe_shutdown();
        assert!(!*shutdown_rx.borrow());
        lan.stop();
        shutdown_rx.changed().await.unwrap();
        assert!(*shutdown_rx.borrow());
    }
}
