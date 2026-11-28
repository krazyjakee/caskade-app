/// Device metadata and connection types mirroring `caskade-sync`.
enum DeviceKind {
  desktop('Desktop'),
  laptop('Laptop'),
  handheld('Handheld'),
  tv('TV');

  const DeviceKind(this.label);
  final String label;
}

enum DeviceOs {
  linux('Linux'),
  windows('Windows'),
  mac('macOS');

  const DeviceOs(this.label);
  final String label;
}

/// How the companion app currently reaches a paired Caskade instance.
enum LinkQuality {
  lan('LAN'),
  direct('Direct'),
  relay('Relay'),
  reconnecting('Reconnecting'),
  offline('Offline');

  const LinkQuality(this.label);
  final String label;

  bool get isReachable =>
      this == LinkQuality.lan ||
      this == LinkQuality.direct ||
      this == LinkQuality.relay;
}

/// A paired Caskade instance that this phone or tablet can control.
class PairedInstance {
  const PairedInstance({
    required this.id,
    required this.name,
    required this.kind,
    required this.os,
    required this.link,
    required this.activeAccount,
    required this.consoleMode,
    required bool canWake,
    this.wakeMacs = const [],
    this.runningGameId,
    this.runningGameTitle,
    this.lastSync,
  }) : _canWake = canWake;

  /// Peer endpoint identifier (iroh `EndpointId` encoded string).
  final String id;
  final String name;
  final DeviceKind kind;
  final DeviceOs os;
  final LinkQuality link;
  final String activeAccount;
  final bool consoleMode;
  final bool _canWake;

  /// Wired and wireless MAC addresses (`aa:bb:cc:dd:ee:ff`) reported by the
  /// paired desktop Caskade instance (`remote_play::local_macs`).
  final List<String> wakeMacs;
  final String? runningGameId;
  final String? runningGameTitle;
  final DateTime? lastSync;

  bool get canWake => _canWake || wakeMacs.isNotEmpty;
  bool get isPlaying => runningGameId != null;

  PairedInstance copyWith({
    String? name,
    DeviceKind? kind,
    DeviceOs? os,
    LinkQuality? link,
    String? activeAccount,
    bool? consoleMode,
    bool? canWake,
    List<String>? wakeMacs,
    Object? runningGameId = _unset,
    Object? runningGameTitle = _unset,
    DateTime? lastSync,
  }) {
    return PairedInstance(
      id: id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      os: os ?? this.os,
      link: link ?? this.link,
      activeAccount: activeAccount ?? this.activeAccount,
      consoleMode: consoleMode ?? this.consoleMode,
      canWake: canWake ?? _canWake,
      wakeMacs: wakeMacs ?? this.wakeMacs,
      runningGameId: identical(runningGameId, _unset)
          ? this.runningGameId
          : runningGameId as String?,
      runningGameTitle: identical(runningGameTitle, _unset)
          ? this.runningGameTitle
          : runningGameTitle as String?,
      lastSync: lastSync ?? this.lastSync,
    );
  }
}

/// An unpaired Caskade device discovered on the local network via mDNS.
class NearbyInstance {
  const NearbyInstance({
    required this.id,
    required this.name,
    required this.kind,
    required this.os,
    this.addrs = const [],
  });

  final String id;
  final String name;
  final DeviceKind kind;
  final DeviceOs os;

  /// Direct LAN socket addresses (`ip:port`) announced over mDNS, if any.
  final List<String> addrs;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! NearbyInstance ||
        other.id != id ||
        other.name != name ||
        other.kind != kind ||
        other.os != os ||
        other.addrs.length != addrs.length) {
      return false;
    }
    for (var i = 0; i < addrs.length; i++) {
      if (other.addrs[i] != addrs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(id, name, kind, os, Object.hashAll(addrs));
}

/// In-flight 6-digit code pairing session (`caskade-sync::CodePairing`).
class CodePairingSession {
  const CodePairingSession({
    required this.deviceId,
    required this.deviceName,
    required this.kind,
    required this.os,
    required this.code,
    required this.expiresAt,
  });

  final String deviceId;
  final String deviceName;
  final DeviceKind kind;
  final DeviceOs os;
  final String code;
  final DateTime expiresAt;

  /// Formats `123456` as `123 456` for easy visual verification.
  String get formattedCode {
    if (code.length != 6) return code;
    return '${code.substring(0, 3)} ${code.substring(3)}';
  }
}

/// Lightweight validator and redactor for `caskade://pair?t=caskadepair…`
/// pairing links.
///
/// The actual cryptographic decode happens in Rust (`caskade_sync::PairingLink`),
/// and raw link credentials are never logged or displayed in errors.
abstract final class PairingLinkParser {
  static const String scheme = 'caskade';
  static const String host = 'pair';
  static const String prefix = 'caskade://pair?t=';
  static const String ticketKind = 'caskadepair';
  static const String redactedPlaceholder = '<redacted pairing link>';

  static final RegExp _base32Pattern = RegExp(r'^[a-z2-7]+$');
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]+');
  static final RegExp _whitespaceRun = RegExp(r'\s+');
  static final RegExp _redactUriPattern = RegExp(
    r'''caskade://pair[^\s"'<>]*''',
    caseSensitive: false,
  );
  static final RegExp _redactTicketPattern = RegExp(
    r'caskadepair[a-z0-9]{4,}',
    caseSensitive: false,
  );

  /// Returns whether [raw] uses the `caskade://pair` URI scheme and host.
  static bool isPairingUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == scheme && uri.host.toLowerCase() == host;
  }

  /// Returns whether [raw] looks structurally like a valid pairing link or
  /// bare `caskadepair…` ticket.
  static bool looksValid(String raw) => _extractTicket(raw) != null;

  /// Extracts an optional, sanitised `&name=` display hint from a
  /// `caskade://pair` URI, or returns `null` if absent or unsafe.
  static String? extractDisplayNameHint(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != scheme ||
        uri.host.toLowerCase() != host) {
      return null;
    }
    String? rawName;
    for (final entry in uri.queryParameters.entries) {
      if (entry.key.toLowerCase() == 'name') {
        rawName = entry.value;
        break;
      }
    }
    if (rawName == null) return null;
    final cleaned = rawName
        .replaceAll(_controlChars, ' ')
        .replaceAll(_whitespaceRun, ' ')
        .trim();
    if (cleaned.isEmpty) return null;
    if (_redactUriPattern.hasMatch(cleaned) ||
        _redactTicketPattern.hasMatch(cleaned)) {
      return null;
    }
    return cleaned.length > 64 ? cleaned.substring(0, 64).trimRight() : cleaned;
  }

  /// Replaces any raw `caskade://pair…` URI or `caskadepair…` ticket in [text]
  /// with [redactedPlaceholder] so credentials never leak into logs or UI.
  static String redact(String text) {
    return text
        .replaceAll(_redactUriPattern, redactedPlaceholder)
        .replaceAll(_redactTicketPattern, redactedPlaceholder);
  }

  static String? _extractTicket(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    String? ticket;
    if (trimmed.toLowerCase().startsWith('$scheme://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null ||
          uri.scheme.toLowerCase() != scheme ||
          uri.host.toLowerCase() != host) {
        return null;
      }
      for (final entry in uri.queryParameters.entries) {
        if (entry.key.toLowerCase() == 't') {
          ticket = entry.value.trim().toLowerCase();
          break;
        }
      }
    } else {
      ticket = trimmed.toLowerCase().split(RegExp('[&#]')).first.trim();
    }

    if (ticket == null || !ticket.startsWith(ticketKind)) return null;
    final payload = ticket.substring(ticketKind.length);
    if (payload.length < 16) return null;
    if (!_base32Pattern.hasMatch(payload)) return null;
    return ticket;
  }
}

const Object _unset = Object();
