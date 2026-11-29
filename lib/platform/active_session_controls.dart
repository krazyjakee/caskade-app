import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Method channel bridging Dart active-session state to Android's ongoing
/// notification and iOS's ActivityKit Live Activity.
const String activeSessionChannelName = 'dev.caskade.app/active_session';

/// Whether the current host runtime has a native active-session quick-controls
/// implementation (Android's ongoing notification).
///
/// iOS Live Activities are deferred until the `CaskadeLiveActivity` WidgetKit
/// extension target is signed and embedded (#31), so iOS hides the toggle.
bool get isActiveSessionPlatformSupported => !kIsWeb && Platform.isAndroid;

/// Snapshot of the currently running game surfaced in OS quick controls.
@immutable
class ActiveSessionSnapshot {
  const ActiveSessionSnapshot({
    required this.gameId,
    required this.gameTitle,
    required this.instanceId,
    required this.instanceName,
    required this.startedAt,
  });

  final String gameId;
  final String gameTitle;
  final String instanceId;
  final String instanceName;
  final DateTime startedAt;

  /// Serialises this snapshot for the native platform channel.
  Map<String, Object> toMap() => {
    'gameId': gameId,
    'gameTitle': gameTitle,
    'instanceId': instanceId,
    'instanceName': instanceName,
    'startedAtMillis': startedAt.millisecondsSinceEpoch,
  };

  /// Returns whether [other] represents the same running game on the same host.
  bool isSameSession(ActiveSessionSnapshot other) =>
      gameId == other.gameId && instanceId == other.instanceId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ActiveSessionSnapshot &&
        other.gameId == gameId &&
        other.gameTitle == gameTitle &&
        other.instanceId == instanceId &&
        other.instanceName == instanceName &&
        other.startedAt == startedAt;
  }

  @override
  int get hashCode =>
      Object.hash(gameId, gameTitle, instanceId, instanceName, startedAt);

  @override
  String toString() =>
      'ActiveSessionSnapshot(gameId: $gameId, gameTitle: $gameTitle, '
      'instanceId: $instanceId, instanceName: $instanceName, '
      'startedAt: $startedAt)';
}

/// Quick actions invoked from Android's ongoing notification or iOS's Live
/// Activity.
enum ActiveSessionAction {
  openRemote('openRemote'),
  stopGame('stopGame');

  const ActiveSessionAction(this.wireName);

  final String wireName;

  /// Parses a wire value (string or `{action: ...}` map) from native code.
  static ActiveSessionAction? tryParse(Object? raw) {
    final Object? value = raw is Map<Object?, Object?> ? raw['action'] : raw;
    if (value is! String) return null;
    return switch (value.trim().toLowerCase()) {
      'openremote' || 'open_remote' || 'remote' => openRemote,
      'stopgame' || 'stop_game' || 'stop' => stopGame,
      _ => null,
    };
  }
}

/// Platform bridge abstraction for active-session quick controls.
abstract class ActiveSessionBridge {
  const ActiveSessionBridge();

  /// Requests OS notification or Live Activity permission where required.
  /// Returns `true` when active-session controls may be displayed.
  Future<bool> requestPermission();

  /// Checks whether OS notifications / Live Activities are currently enabled.
  Future<bool> areNotificationsEnabled();

  /// Shows or updates the active-session notification / Live Activity.
  Future<void> showOrUpdate(ActiveSessionSnapshot session);

  /// Clears any active-session notification / Live Activity.
  Future<void> clear();

  /// Stream of quick-action events triggered from the OS surface.
  Stream<ActiveSessionAction> get actions;

  /// Consumes a quick action captured during a cold launch, if any.
  Future<ActiveSessionAction?> takePendingAction() async => null;

  /// Whether this platform offers active-session quick controls at all. The
  /// opt-out switch is hidden when `false`.
  bool get isAvailable => true;

  /// Releases resources owned by this bridge.
  void dispose() {}
}

/// No-op [ActiveSessionBridge] used on unsupported platforms and headless test
/// hosts where no native notification or Live Activity channel is attached.
class NoopActiveSessionBridge extends ActiveSessionBridge {
  const NoopActiveSessionBridge({this.available = true});

  /// Whether the opt-out switch is still shown (headless tests keep it).
  final bool available;

  @override
  bool get isAvailable => available;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> areNotificationsEnabled() async => false;

  @override
  Future<void> showOrUpdate(ActiveSessionSnapshot session) async {}

  @override
  Future<void> clear() async {}

  @override
  Stream<ActiveSessionAction> get actions =>
      const Stream<ActiveSessionAction>.empty();
}

/// Returns a [MethodChannelActiveSessionBridge] on Android, an unavailable
/// [NoopActiveSessionBridge] on iOS (Live Activities deferred, #31), or a
/// [NoopActiveSessionBridge] on other platforms and test hosts.
ActiveSessionBridge createDefaultActiveSessionBridge() {
  if (isActiveSessionPlatformSupported) {
    return MethodChannelActiveSessionBridge();
  }
  if (!kIsWeb && Platform.isIOS) {
    return const NoopActiveSessionBridge(available: false);
  }
  return const NoopActiveSessionBridge();
}

/// Default [ActiveSessionBridge] backed by Flutter's [MethodChannel].
///
/// Catches [MissingPluginException] and uninitialised-binding errors cleanly so
/// unsupported platforms and unit/widget tests never crash.
class MethodChannelActiveSessionBridge extends ActiveSessionBridge {
  MethodChannelActiveSessionBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(activeSessionChannelName) {
    _ensureHandlerRegistered();
  }

  final MethodChannel _channel;
  final StreamController<ActiveSessionAction> _actionsController =
      StreamController<ActiveSessionAction>.broadcast();
  bool _handlerRegistered = false;
  bool _disposed = false;

  @override
  Stream<ActiveSessionAction> get actions => _actionsController.stream;

  @override
  Future<bool> requestPermission() async {
    if (_disposed || !_ensureHandlerRegistered()) return false;
    try {
      final result = await _channel.invokeMethod<bool>('requestPermission');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    if (_disposed || !_ensureHandlerRegistered()) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'areNotificationsEnabled',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> showOrUpdate(ActiveSessionSnapshot session) async {
    if (_disposed || !_ensureHandlerRegistered()) return;
    try {
      await _channel.invokeMethod<void>('showOrUpdate', session.toMap());
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Never crash if the OS declines a notification or Live Activity update.
    }
  }

  @override
  Future<void> clear() async {
    if (_disposed || !_ensureHandlerRegistered()) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Never crash on dismissal failure.
    }
  }

  @override
  Future<ActiveSessionAction?> takePendingAction() async {
    if (_disposed || !_ensureHandlerRegistered()) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('takePendingAction');
      return ActiveSessionAction.tryParse(raw);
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
    if (_handlerRegistered && _isBindingReady()) {
      _channel.setMethodCallHandler(null);
    }
    _handlerRegistered = false;
    unawaited(_actionsController.close());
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
    if (_disposed || _actionsController.isClosed) return;
    final action = switch (call.method) {
      'onAction' => ActiveSessionAction.tryParse(call.arguments),
      _ => ActiveSessionAction.tryParse(call.method),
    };
    if (action != null) {
      _actionsController.add(action);
    }
  }
}
