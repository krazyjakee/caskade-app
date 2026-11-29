import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Why a link was refused before it was sent or queued, mirroring
/// `InstallUrlError` in `rust/src/install_url.rs`.
enum InstallLinkError {
  empty,
  tooLong,
  malformed,
  localPath,
  invalidWebUrl,
  magnetWithoutHash,
  invalidDeepLink,
  unsupportedScheme,
}

/// Thrown by [InstallLink.parse]. Never carries the raw link.
class InstallLinkException implements Exception {
  const InstallLinkException(this.error);

  final InstallLinkError error;

  @override
  String toString() => 'InstallLinkException(${error.name})';
}

/// What an [InstallLink] downloads from.
enum InstallLinkKind { web, magnet }

/// A validated link a paired desktop can install a game from: an HTTP(S) URL
/// with a host and no credentials, or a magnet link naming a BitTorrent info
/// hash. `caskade://install?url=…` links are unwrapped; `file:` URLs,
/// `?path=` links and local paths are refused, matching what desktop Caskade
/// accepts from a companion.
///
/// Download URLs can carry signed tokens: [toString] and [redact] show only
/// the host (or a magnet link's display name), never the URL.
@immutable
class InstallLink {
  const InstallLink._({
    required this.url,
    required this.kind,
    required this.host,
    this.displayName,
  });

  /// Longest URL accepted, matching `MAX_INSTALL_URL_BYTES` in Rust so the
  /// `RequestInstall` frame fits one command.
  static const int maxBytes = 3800;

  /// Longest magnet display name kept for labels.
  static const int maxLabelLength = 80;

  static const String redactedPlaceholder = '<install link>';

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F-\x9F]');
  static final RegExp _drivePath = RegExp(r'^[A-Za-z]:([\\/]|$)');

  /// The web or magnet URL sent to the host.
  final String url;
  final InstallLinkKind kind;

  /// Web host, or empty for magnet links.
  final String host;

  /// A magnet link's sanitised `dn` display name, if any.
  final String? displayName;

  /// The safe label inferred from the link: the magnet display name or the
  /// web host, or `null` for a magnet link without a name.
  String? get inferredLabel => displayName ?? (host.isEmpty ? null : host);

  /// Validates [raw], throwing [InstallLinkException] when it can't be sent.
  static InstallLink parse(String raw) {
    final value = raw.trim();
    if (value.isEmpty) throw const InstallLinkException(InstallLinkError.empty);
    if (utf8.encode(value).length > maxBytes) {
      throw const InstallLinkException(InstallLinkError.tooLong);
    }
    if (_controlChars.hasMatch(value)) {
      throw const InstallLinkException(InstallLinkError.malformed);
    }
    if (_looksLikeLocalPath(value)) {
      throw const InstallLinkException(InstallLinkError.localPath);
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme.isEmpty) {
      throw const InstallLinkException(InstallLinkError.malformed);
    }
    if (uri.scheme.toLowerCase() == 'caskade') {
      return _unwrapDeepLink(uri);
    }
    return _webOrMagnet(value, uri);
  }

  /// Like [parse], but returns `null` instead of throwing.
  static InstallLink? tryParse(String raw) {
    try {
      return parse(raw);
    } on InstallLinkException {
      return null;
    }
  }

  /// The reason [raw] can't be sent, or `null` when it can.
  static InstallLinkError? validate(String raw) {
    try {
      parse(raw);
      return null;
    } on InstallLinkException catch (error) {
      return error.error;
    }
  }

  /// Whether [raw] is a `caskade://install…` deep link, valid or not.
  static bool isInstallDeepLink(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'caskade') return false;
    return _action(uri) == 'install';
  }

  /// Whether [raw] looks like something meant to be installed from (a web,
  /// magnet, file or `caskade://install` link), valid or not.
  static bool looksLikeInstallLink(String raw) {
    if (isInstallDeepLink(raw)) return true;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return false;
    return const <String>{
      'http',
      'https',
      'magnet',
      'file',
    }.contains(uri.scheme.toLowerCase());
  }

  /// The part of [raw] safe to log or show: the web host or magnet display
  /// name, or a placeholder.
  static String redact(String raw) {
    final link = tryParse(raw);
    if (link == null) return redactedPlaceholder;
    return link.inferredLabel ?? redactedPlaceholder;
  }

  static InstallLink _unwrapDeepLink(Uri link) {
    if (_action(link) != 'install') {
      throw const InstallLinkException(InstallLinkError.invalidDeepLink);
    }
    final Map<String, List<String>> query;
    try {
      query = link.queryParametersAll;
    } on FormatException {
      throw const InstallLinkException(InstallLinkError.invalidDeepLink);
    }
    if (query.containsKey('path')) {
      throw const InstallLinkException(InstallLinkError.localPath);
    }
    final urls = query['url'] ?? const <String>[];
    if (urls.length != 1) {
      throw const InstallLinkException(InstallLinkError.invalidDeepLink);
    }
    final inner = urls.single.trim();
    if (inner.isEmpty || _controlChars.hasMatch(inner)) {
      throw const InstallLinkException(InstallLinkError.invalidDeepLink);
    }
    if (_looksLikeLocalPath(inner)) {
      throw const InstallLinkException(InstallLinkError.localPath);
    }
    final uri = Uri.tryParse(inner);
    if (uri == null ||
        uri.scheme.isEmpty ||
        uri.scheme.toLowerCase() == 'caskade') {
      throw const InstallLinkException(InstallLinkError.invalidDeepLink);
    }
    return _webOrMagnet(inner, uri);
  }

  static InstallLink _webOrMagnet(String value, Uri uri) {
    switch (uri.scheme.toLowerCase()) {
      case 'http':
      case 'https':
        if (uri.host.isEmpty || uri.userInfo.isNotEmpty) {
          throw const InstallLinkException(InstallLinkError.invalidWebUrl);
        }
        return InstallLink._(
          url: value,
          kind: InstallLinkKind.web,
          host: uri.host.toLowerCase(),
        );
      case 'magnet':
        final Map<String, List<String>> query;
        try {
          query = uri.queryParametersAll;
        } on FormatException {
          throw const InstallLinkException(InstallLinkError.magnetWithoutHash);
        }
        final hasHash = (query['xt'] ?? const <String>[]).any(
          (xt) => xt.startsWith('urn:btih:'),
        );
        if (!hasHash) {
          throw const InstallLinkException(InstallLinkError.magnetWithoutHash);
        }
        return InstallLink._(
          url: value,
          kind: InstallLinkKind.magnet,
          host: '',
          displayName: _sanitiseLabel(query['dn']?.first),
        );
      case 'file':
        throw const InstallLinkException(InstallLinkError.localPath);
      default:
        throw const InstallLinkException(InstallLinkError.unsupportedScheme);
    }
  }

  /// `caskade://install?…`, or `caskade:install?…` from strict handlers.
  static String _action(Uri uri) {
    final action = '${uri.host}${uri.path}';
    var start = 0;
    var end = action.length;
    while (start < end && action[start] == '/') {
      start++;
    }
    while (end > start && action[end - 1] == '/') {
      end--;
    }
    return action.substring(start, end).toLowerCase();
  }

  static bool _looksLikeLocalPath(String value) {
    return value.startsWith('/') ||
        value.startsWith(r'\') ||
        value.startsWith('~') ||
        _drivePath.hasMatch(value);
  }

  static String? _sanitiseLabel(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .replaceAll(_controlChars, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return null;
    return cleaned.length > maxLabelLength
        ? cleaned.substring(0, maxLabelLength).trimRight()
        : cleaned;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is InstallLink && other.url == url);

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() =>
      'InstallLink(${kind.name}, ${inferredLabel ?? redactedPlaceholder})';
}

/// Why a host refused a `RequestInstall` (`CommandResult.code`), matching
/// `result_code` in `rust/src/protocol.rs`.
enum InstallRefusalCode {
  disabled('disabled'),
  forbidden('forbidden'),
  invalidUrl('invalidUrl'),
  unavailable('unavailable');

  const InstallRefusalCode(this.wireName);

  final String wireName;

  static InstallRefusalCode? tryParse(String? raw) {
    for (final code in values) {
      if (code.wireName == raw) return code;
    }
    return null;
  }
}

/// Where a queued install request stands.
enum InstallQueueStatus {
  queued,
  sending,
  sent,
  failed;

  static InstallQueueStatus fromWire(String raw) {
    for (final status in values) {
      if (status.name == raw) return status;
    }
    return InstallQueueStatus.queued;
  }
}

/// Why a queued install request is still waiting or failed, stored in
/// [InstallQueueItem.lastError]. Host refusals use the wire
/// [InstallRefusalCode] names.
abstract final class InstallQueueError {
  /// The target device was offline or the connection dropped.
  static const String unreachable = 'unreachable';

  /// The target device is online but doesn't take install requests (remote
  /// control is off, nobody may install, or it needs updating).
  static const String notAccepting = 'notAccepting';

  /// The host refused without saying why.
  static const String refused = 'refused';

  /// The target device is no longer paired.
  static const String unknownDevice = 'unknownDevice';
}

/// An install request saved on this phone until its target desktop takes it.
///
/// [url] can carry signed download tokens: [toString] shows only the host.
@immutable
class InstallQueueItem {
  const InstallQueueItem({
    required this.id,
    required this.targetInstanceId,
    required this.url,
    required this.createdAt,
    required this.position,
    this.label,
    this.status = InstallQueueStatus.queued,
    this.lastError,
    this.hostRequestId,
  });

  final String id;
  final String targetInstanceId;
  final String url;

  /// The user's name for this install, or the name inferred from the link.
  final String? label;
  final DateTime createdAt;
  final InstallQueueStatus status;
  final String? lastError;

  /// Sort key: lower values come first.
  final int position;

  /// The host's install request id once it was sent.
  final String? hostRequestId;

  InstallLink? get link => InstallLink.tryParse(url);

  /// The host or magnet display name, safe to show.
  String get safeHost => InstallLink.redact(url);

  /// The name to show: the label, else the inferred name, else the host.
  String get displayLabel {
    final custom = label?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return safeHost;
  }

  /// Whether this request still needs sending (queued, sending or failed).
  bool get isPending => status != InstallQueueStatus.sent;

  /// Whether this request can be sent now (queued or failed).
  bool get isSendable =>
      status == InstallQueueStatus.queued ||
      status == InstallQueueStatus.failed;

  InstallQueueItem copyWith({
    String? targetInstanceId,
    Object? label = _unset,
    InstallQueueStatus? status,
    Object? lastError = _unset,
    int? position,
    Object? hostRequestId = _unset,
  }) {
    return InstallQueueItem(
      id: id,
      targetInstanceId: targetInstanceId ?? this.targetInstanceId,
      url: url,
      createdAt: createdAt,
      position: position ?? this.position,
      label: identical(label, _unset) ? this.label : label as String?,
      status: status ?? this.status,
      lastError: identical(lastError, _unset)
          ? this.lastError
          : lastError as String?,
      hostRequestId: identical(hostRequestId, _unset)
          ? this.hostRequestId
          : hostRequestId as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InstallQueueItem &&
          other.id == id &&
          other.targetInstanceId == targetInstanceId &&
          other.url == url &&
          other.label == label &&
          other.createdAt == createdAt &&
          other.status == status &&
          other.lastError == lastError &&
          other.position == position &&
          other.hostRequestId == hostRequestId);

  @override
  int get hashCode => Object.hash(
    id,
    targetInstanceId,
    url,
    label,
    createdAt,
    status,
    lastError,
    position,
    hostRequestId,
  );

  @override
  String toString() =>
      'InstallQueueItem(id: $id, target: $targetInstanceId, '
      'link: $safeHost, status: ${status.name}, lastError: $lastError)';
}

const Object _unset = Object();
