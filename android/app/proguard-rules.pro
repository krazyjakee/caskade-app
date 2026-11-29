# R8 rules for Caskade Companion release builds (#29).

# Platform-channel handlers and receivers. Most are referenced directly from
# MainActivity, but keep the package whole so reflective lookups (manifest
# receivers, PlatformView factories) survive shrinking.
-keep class dev.caskade.caskade_app.** { *; }

# The Rust bridge (libcaskade_companion_bridge.so) calls into these over JNI:
# rustls-platform-verifier (reqwest's TLS verification on Android) and the
# Android context used by netdev / n0-dns-resolver.
-keep, includedescriptorclasses class org.rustls.platformverifier.** { *; }
-dontwarn org.rustls.platformverifier.**

# Keep native method names so JNI_OnLoad / RegisterNatives lookups resolve.
-keepclasseswithmembernames class * {
    native <methods>;
}
