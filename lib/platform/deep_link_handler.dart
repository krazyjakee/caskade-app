import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/device.dart';

/// Method channel bridging incoming `caskade://pair` OS deep links from
/// Android and iOS into Flutter.
const String deepLinkChannelName = 'dev.caskade.app/deep_links';

/// Whether the current host runtime has a native OS deep-link bridge.
bool get isDeepLinkPlatformSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Platform bridge abstraction for receiving `caskade://pair` deep links on
/// cold start and warm resume.
///
/// Raw pairing URLs contain single-use capability grants and must never be
/// logged or exposed in diagnostic strings.
abstract class DeepLinkBridge {
  const DeepLinkBridge();

  /// Consumes a cold-start `caskade://pair` URI captured before Dart finished
  /// initialising, or returns `null` if none was queued.
  Future<String?> takeInitialLink();

  /// Broadcast stream of `caskade://pair` URIs received while the app is open
  /// or resumed from the background.
  Stream<String> get links;

  /// Releases resources owned by this bridge.
  void dispose() {}
}

/// No-op [DeepLinkBridge] used on unsupported platforms and headless tests.
class NoopDeepLinkBridge extends DeepLinkBridge {
  const NoopDeepLinkBridge();

  @override
  Future<String?> takeInitialLink() async => null;

  @override
  Stream<String> get links => const Stream<String>.empty();
}

/// Returns a [MethodChannelDeepLinkBridge] on Android and iOS, or a
/// [NoopDeepLinkBridge] on unsupported platforms and test hosts.
DeepLinkBridge createDefaultDeepLinkBridge() {
  if (isDeepLinkPlatformSupported) {
    return MethodChannelDeepLinkBridge();
  }
  return const NoopDeepLinkBridge();
}

/// Default [DeepLinkBridge] backed by Flutter's [MethodChannel].
///
/// Catches [MissingPluginException] and uninitialised-binding errors cleanly so
/// unsupported platforms and unit/widget tests never crash. Raw pairing URIs
/// are never logged.
class MethodChannelDeepLinkBridge extends DeepLinkBridge {
  MethodChannelDeepLinkBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(deepLinkChannelName) {
    _ensureHandlerRegistered();
  }

  final MethodChannel _channel;
  final StreamController<String> _linksController =
      StreamController<String>.broadcast();
  bool _handlerRegistered = false;
  bool _disposed = false;

  @override
  Stream<String> get links => _linksController.stream;

  @override
  Future<String?> takeInitialLink() async {
    if (_disposed || !_ensureHandlerRegistered()) return null;
    try {
      final raw = await _channel.invokeMethod<String>('takeInitialLink');
      if (raw == null || raw.trim().isEmpty) return null;
      return raw;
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
    unawaited(_linksController.close());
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
    if (_disposed || _linksController.isClosed) return;
    if (call.method != 'onLink' && call.method != 'onDeepLink') return;
    final args = call.arguments;
    final String? raw = args is String
        ? args
        : args is Map<Object?, Object?>
        ? args['uri'] as String? ?? args['link'] as String?
        : null;
    if (raw != null && raw.trim().isNotEmpty) {
      _linksController.add(raw);
    }
  }
}

/// Redacted preview of a `caskade://pair` link safe to display in a
/// confirmation dialog.
///
/// Never stores or prints the raw pairing URI or ticket token.
@immutable
class PairingLinkPreview {
  const PairingLinkPreview({
    required this.isValid,
    this.deviceName,
    this.endpointId,
    this.errorMessage,
  });

  const PairingLinkPreview.valid({this.deviceName, this.endpointId})
    : isValid = true,
      errorMessage = null;

  const PairingLinkPreview.invalid(String message)
    : isValid = false,
      deviceName = null,
      endpointId = null,
      errorMessage = message;

  final String? deviceName;
  final String? endpointId;
  final bool isValid;
  final String? errorMessage;

  /// Compact peer identifier (`abcd1234…90ef12`) suitable for confirmation UI.
  String? get shortEndpointId {
    final id = endpointId?.trim();
    if (id == null || id.isEmpty) return null;
    if (id.length <= 16) return id;
    return '${id.substring(0, 8)}…${id.substring(id.length - 6)}';
  }

  /// Human-readable target device label for the confirmation dialog.
  String get targetLabel {
    final name = deviceName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final shortId = shortEndpointId;
    if (shortId != null) return shortId;
    return 'Caskade computer';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PairingLinkPreview &&
        other.isValid == isValid &&
        other.deviceName == deviceName &&
        other.endpointId == endpointId &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode =>
      Object.hash(isValid, deviceName, endpointId, errorMessage);

  @override
  String toString() =>
      'PairingLinkPreview(isValid: $isValid, deviceName: $deviceName, '
      'endpointId: $shortEndpointId, errorMessage: $errorMessage)';
}

/// Callback that inspects a raw pairing URI and returns a redacted
/// [PairingLinkPreview] without logging or exposing the secret token.
typedef PairingLinkInspectorCallback =
    Future<PairingLinkPreview> Function(String rawLink);

/// Callback that decodes a raw pairing URI (e.g. via Rust `inspectPairingLink`)
/// and returns the peer's public `EndpointId` string.
typedef PairingEndpointIdInspector = Future<String> Function(String rawLink);

/// Validates `caskade://pair?t=caskadepair…` links and builds a redacted
/// [PairingLinkPreview] for user confirmation before any pairing occurs.
abstract final class PairingLinkInspector {
  static const String invalidLinkMessage =
      'That link does not look like a Caskade pairing link. Check that you copied the whole link.';

  /// Inspects [rawLink] structurally via [PairingLinkParser], extracts any
  /// sanitised `&name=` display hint, and optionally invokes
  /// [inspectEndpointId] (such as Rust `inspectPairingLink`) to verify the
  /// ticket signature/expiry and retrieve the public peer ID.
  ///
  /// Raw link credentials are never included in the returned preview or any
  /// error message.
  static Future<PairingLinkPreview> inspect(
    String rawLink, {
    PairingEndpointIdInspector? inspectEndpointId,
  }) async {
    if (!PairingLinkParser.looksValid(rawLink)) {
      return const PairingLinkPreview.invalid(invalidLinkMessage);
    }

    final nameHint = PairingLinkParser.extractDisplayNameHint(rawLink);
    if (inspectEndpointId == null) {
      return PairingLinkPreview.valid(deviceName: nameHint);
    }

    try {
      final rawId = (await inspectEndpointId(rawLink)).trim();
      final endpointId = rawId.isEmpty ? null : rawId;
      return PairingLinkPreview.valid(
        deviceName: nameHint,
        endpointId: endpointId,
      );
    } catch (error) {
      return PairingLinkPreview.invalid(_formatRedactedError(error));
    }
  }

  static String _formatRedactedError(Object error) {
    final String raw;
    if (error is FormatException) {
      raw = error.message;
    } else if (error is StateError) {
      raw = error.message;
    } else {
      final text = error.toString();
      const prefix = 'Exception: ';
      raw = text.startsWith(prefix) ? text.substring(prefix.length) : text;
    }
    final cleaned = PairingLinkParser.redact(raw).trim();
    return cleaned.isEmpty ? invalidLinkMessage : cleaned;
  }
}
