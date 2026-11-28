import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Method channel managing Android's `WifiManager.MulticastLock` while the
/// Devices screen is active so mDNS (`_caskade._udp`) discovery receives LAN
/// announcements without draining battery in the background.
const String multicastLockChannelName = 'dev.caskade.app/multicast_lock';

/// Whether the current host runtime requires acquiring a Wi-Fi multicast lock
/// for LAN mDNS discovery (Android only).
bool get isMulticastLockPlatformSupported => !kIsWeb && Platform.isAndroid;

/// Platform bridge abstraction for Android's `WifiManager.MulticastLock`.
abstract class MulticastLockBridge {
  const MulticastLockBridge();

  /// Acquires the multicast lock. Returns `true` if the lock was acquired.
  Future<bool> acquire();

  /// Releases a previously acquired multicast lock.
  Future<void> release();

  /// Releases any resources owned by this bridge.
  void dispose() {}
}

/// No-op [MulticastLockBridge] used on platforms that do not require an
/// Android `MulticastLock` (such as iOS, desktop, and headless unit tests).
class NoopMulticastLockBridge extends MulticastLockBridge {
  const NoopMulticastLockBridge();

  @override
  Future<bool> acquire() async => false;

  @override
  Future<void> release() async {}
}

/// Returns a [MethodChannelMulticastLockBridge] on Android, or a
/// [NoopMulticastLockBridge] on other platforms.
MulticastLockBridge createDefaultMulticastLockBridge() {
  if (isMulticastLockPlatformSupported) {
    return const MethodChannelMulticastLockBridge();
  }
  return const NoopMulticastLockBridge();
}

/// Default [MulticastLockBridge] backed by Flutter's [MethodChannel].
///
/// Catches [MissingPluginException], [PlatformException], and uninitialised
/// binding errors cleanly so unsupported platforms and tests never crash.
class MethodChannelMulticastLockBridge extends MulticastLockBridge {
  const MethodChannelMulticastLockBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(multicastLockChannelName);

  final MethodChannel _channel;

  @override
  Future<bool> acquire() async {
    if (!_isBindingReady()) return false;
    try {
      final acquired = await _channel.invokeMethod<bool>('acquire');
      return acquired ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> release() async {
    if (!_isBindingReady()) return;
    try {
      await _channel.invokeMethod<void>('release');
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Never crash on release failure.
    }
  }

  bool _isBindingReady() {
    try {
      ServicesBinding.instance;
      return true;
    } on FlutterError {
      return false;
    } on AssertionError {
      return false;
    }
  }
}
