pub mod flags;
// Backport from netdev 0.48: iOS/tvOS SDKs have no SIOCGIFAFLAG_IN6 and libc
// 0.2.190+ defines `in6_ifreq` for macOS only.
#[cfg(target_os = "macos")]
pub mod ipv6_addr_flags;
pub mod mtu;
#[cfg(feature = "gateway")]
pub mod route;
pub mod state;
pub mod types;
