import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Method channel bridging OS network interface transitions (Wi-Fi <-> cellular
/// <-> offline) from Android `ConnectivityManager` and iOS `NWPathMonitor`.
const String networkMonitorChannelName = 'dev.caskade.app/network_monitor';

/// Whether the current host runtime provides a native network transition
/// monitor channel.
bool get isNetworkMonitorPlatformSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Active network transport class reported by the host OS.
enum NetworkInterfaceKind {
  wifi,
  cellular,
  ethernet,
  none,
  other;

  /// Parses a wire string sent over [networkMonitorChannelName].
  static NetworkInterfaceKind parse(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'wifi' => NetworkInterfaceKind.wifi,
      'cellular' => NetworkInterfaceKind.cellular,
      'ethernet' ||
      'wiredethernet' ||
      'wired_ethernet' => NetworkInterfaceKind.ethernet,
      'none' || 'offline' => NetworkInterfaceKind.none,
      _ => NetworkInterfaceKind.other,
    };
  }
}

/// Network interface transition emitted by [NetworkMonitorBridge].
@immutable
class NetworkChangeEvent {
  const NetworkChangeEvent({
    required this.kind,
    this.previousKind,
    this.timestamp,
  });

  final NetworkInterfaceKind kind;
  final NetworkInterfaceKind? previousKind;
  final DateTime? timestamp;

  bool get isConnected => kind != NetworkInterfaceKind.none;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NetworkChangeEvent &&
        other.kind == kind &&
        other.previousKind == previousKind &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode => Object.hash(kind, previousKind, timestamp);

  @override
  String toString() =>
      'NetworkChangeEvent(kind: $kind, previousKind: $previousKind)';
}

/// Platform bridge observing OS network interface transitions so Caskade can
/// notify `iroh` (`Endpoint::network_change`) and recover `Purpose::Control`
/// sessions promptly across Wi-Fi / cellular handoffs.
abstract class NetworkMonitorBridge {
  const NetworkMonitorBridge();

  /// Broadcast stream of OS network interface transitions.
  Stream<NetworkChangeEvent> get changes;

  /// Queries the currently active network interface kind, if supported.
  Future<NetworkInterfaceKind?> currentInterface() async => null;

  /// Releases platform observers and streams owned by this bridge.
  void dispose() {}
}

/// No-op [NetworkMonitorBridge] used on unsupported platforms and headless tests.
class NoopNetworkMonitorBridge extends NetworkMonitorBridge {
  const NoopNetworkMonitorBridge();

  @override
  Stream<NetworkChangeEvent> get changes =>
      const Stream<NetworkChangeEvent>.empty();
}

/// Returns a [MethodChannelNetworkMonitorBridge] on Android and iOS, or a
/// [NoopNetworkMonitorBridge] on unsupported platforms and test hosts.
NetworkMonitorBridge createDefaultNetworkMonitorBridge() {
  if (isNetworkMonitorPlatformSupported) {
    return MethodChannelNetworkMonitorBridge();
  }
  return const NoopNetworkMonitorBridge();
}

/// Default [NetworkMonitorBridge] backed by Flutter's [MethodChannel].
///
/// Catches [MissingPluginException], [PlatformException], and uninitialised
/// binding errors cleanly so unsupported platforms and tests never crash.
class MethodChannelNetworkMonitorBridge extends NetworkMonitorBridge {
  MethodChannelNetworkMonitorBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(networkMonitorChannelName) {
    if (_ensureHandlerRegistered()) {
      unawaited(_startNativeMonitor());
    }
  }

  final MethodChannel _channel;
  final StreamController<NetworkChangeEvent> _changesController =
      StreamController<NetworkChangeEvent>.broadcast();
  NetworkInterfaceKind? _lastKind;
  bool _handlerRegistered = false;
  bool _started = false;
  bool _disposed = false;

  @override
  Stream<NetworkChangeEvent> get changes => _changesController.stream;

  @override
  Future<NetworkInterfaceKind?> currentInterface() async {
    if (_disposed || !_ensureHandlerRegistered()) return null;
    try {
      final raw = await _channel.invokeMethod<String>('currentInterface');
      if (raw == null || raw.trim().isEmpty) return null;
      final kind = NetworkInterfaceKind.parse(raw);
      _lastKind = kind;
      return kind;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_started && _isBindingReady()) {
      unawaited(_channel.invokeMethod<void>('stop').catchError((Object _) {}));
    }
    _started = false;
    if (_handlerRegistered && _isBindingReady()) {
      _channel.setMethodCallHandler(null);
    }
    _handlerRegistered = false;
    unawaited(_changesController.close());
  }

  Future<void> _startNativeMonitor() async {
    if (_disposed || _started) return;
    _started = true;
    try {
      final raw = await _channel.invokeMethod<String>('start');
      if (!_disposed && raw != null && raw.trim().isNotEmpty) {
        _lastKind ??= NetworkInterfaceKind.parse(raw);
      }
    } on MissingPluginException {
      _started = false;
    } on PlatformException {
      _started = false;
    }
  }

  bool _ensureHandlerRegistered() {
    if (_disposed) return false;
    if (_handlerRegistered) return true;
    if (!_isBindingReady()) return false;
    _channel.setMethodCallHandler(_handleNativeCall);
    _handlerRegistered = true;
    return true;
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

  Future<void> _handleNativeCall(MethodCall call) async {
    if (_disposed || _changesController.isClosed) return;
    if (call.method != 'onNetworkChanged') return;
    final args = call.arguments;
    String? rawKind;
    String? rawPrevious;
    if (args is String) {
      rawKind = args;
    } else if (args is Map<Object?, Object?>) {
      rawKind = args['kind'] as String?;
      rawPrevious = args['previousKind'] as String?;
    }
    if (rawKind == null || rawKind.trim().isEmpty) return;

    final nextKind = NetworkInterfaceKind.parse(rawKind);
    final previousKind = rawPrevious != null && rawPrevious.trim().isNotEmpty
        ? NetworkInterfaceKind.parse(rawPrevious)
        : _lastKind;
    _lastKind = nextKind;

    _changesController.add(
      NetworkChangeEvent(
        kind: nextKind,
        previousKind: previousKind,
        timestamp: DateTime.now(),
      ),
    );
  }
}
