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

/// Host OS power action a paired companion can request over `Purpose::Control`.
enum HostPowerAction {
  sleep('sleep', 'Sleep'),
  reboot('reboot', 'Restart'),
  shutdown('shutdown', 'Shut down');

  const HostPowerAction(this.wireName, this.label);

  /// Wire identifier matching `crates/caskade-sync/src/control.rs::PowerAction`.
  final String wireName;
  final String label;

  /// Whether this action requires explicit confirmation before dispatching.
  bool get isDestructive =>
      this == HostPowerAction.reboot || this == HostPowerAction.shutdown;
}

/// Which remote power actions a connected Caskade host supports and permits
/// right now.
class HostPowerCapabilities {
  const HostPowerCapabilities({
    this.sleep = false,
    this.reboot = false,
    this.shutdown = false,
  });

  static const HostPowerCapabilities none = HostPowerCapabilities();

  final bool sleep;
  final bool reboot;
  final bool shutdown;

  bool get any => sleep || reboot || shutdown;
  bool get isEmpty => !any;

  bool supports(HostPowerAction action) {
    return switch (action) {
      HostPowerAction.sleep => sleep,
      HostPowerAction.reboot => reboot,
      HostPowerAction.shutdown => shutdown,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HostPowerCapabilities &&
            other.sleep == sleep &&
            other.reboot == reboot &&
            other.shutdown == shutdown);
  }

  @override
  int get hashCode => Object.hash(sleep, reboot, shutdown);
}

/// Validator and normaliser for Wake-on-LAN IEEE 48-bit unicast MAC addresses,
/// matching `rust/src/wol.rs`.
abstract final class WakeMacParser {
  static final RegExp _hexByte = RegExp(r'^[0-9a-fA-F]{2}$');

  /// Parses `aa:bb:cc:dd:ee:ff` or `aa-bb-cc-dd-ee-ff` into canonical lowercase
  /// colon-separated form, rejecting mixed separators, malformed octets,
  /// all-zero, broadcast (`ff:ff:ff:ff:ff:ff`), and multicast addresses.
  static String? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final hasColon = trimmed.contains(':');
    final hasDash = trimmed.contains('-');
    if (hasColon == hasDash) return null;
    final separator = hasColon ? ':' : '-';
    final parts = trimmed.split(separator);
    if (parts.length != 6) return null;

    final octets = List<int>.filled(6, 0);
    for (var i = 0; i < 6; i++) {
      final part = parts[i];
      if (!_hexByte.hasMatch(part)) return null;
      octets[i] = int.parse(part, radix: 16);
    }

    final allZero = octets.every((b) => b == 0);
    final allFf = octets.every((b) => b == 0xff);
    final isMulticast = (octets[0] & 0x01) != 0;
    if (allZero || allFf || isMulticast) return null;

    return octets.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
  }

  /// Parses and deduplicates valid unicast MAC addresses while preserving the
  /// input order so the host's preferred/first valid interface stays first.
  static List<String> normaliseList(Iterable<String> rawMacs) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in rawMacs) {
      final parsed = parse(raw);
      if (parsed != null && seen.add(parsed)) {
        out.add(parsed);
      }
    }
    return List<String>.unmodifiable(out);
  }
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
    this.wakeMacsAutoDiscovered = false,
    this.wakeMacsUserEdited = false,
    this.discoveredWolMacs = const [],
    this.powerCapabilities = HostPowerCapabilities.none,
    this.canRequestInstall = false,
    this.streamHostId,
    this.canPairStream = false,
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
  /// paired desktop Caskade instance (`remote_play::local_macs`) or overridden
  /// manually by the user.
  final List<String> wakeMacs;

  /// Whether [wakeMacs] were learned automatically from the host's
  /// `InstanceState.wolMacs`.
  final bool wakeMacsAutoDiscovered;

  /// Whether the user explicitly saved a custom Wake-on-LAN MAC override that
  /// automatic `InstanceState.wolMacs` updates must not overwrite.
  final bool wakeMacsUserEdited;

  /// Most recent valid `wolMacs` advertised by the host, retained so clearing
  /// a manual override can fall back to automatic discovery immediately.
  final List<String> discoveredWolMacs;

  /// Remote power actions the connected host currently permits.
  final HostPowerCapabilities powerCapabilities;

  /// Whether the host takes `RequestInstall` right now: remote control is on
  /// and its active account may install (`InstanceState.canRequestInstall`).
  final bool canRequestInstall;

  /// The id the phone's Moonlight knows this instance's streaming host by
  /// (`InstanceState.streamHostId`), while it hosts streams; `null` otherwise.
  final String? streamHostId;

  /// Whether the host takes a relayed Moonlight pairing code right now
  /// (`InstanceState.canPairStream`): it hosts, remote control is on and an
  /// admin is signed in.
  final bool canPairStream;

  final String? runningGameId;
  final String? runningGameTitle;
  final DateTime? lastSync;

  bool get canWake => _canWake || wakeMacs.isNotEmpty;
  String? get primaryWakeMac => wakeMacs.isEmpty ? null : wakeMacs.first;
  bool get canPowerControl => link.isReachable && powerCapabilities.any;

  /// Whether an install request can be sent to this instance right now.
  bool get canSendInstallRequests => link.isReachable && canRequestInstall;

  /// Whether games can be streamed from this instance to this phone.
  bool get hostsStreams => streamHostId != null;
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
    bool? wakeMacsAutoDiscovered,
    bool? wakeMacsUserEdited,
    List<String>? discoveredWolMacs,
    HostPowerCapabilities? powerCapabilities,
    bool? canRequestInstall,
    Object? streamHostId = _unset,
    bool? canPairStream,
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
      wakeMacsAutoDiscovered:
          wakeMacsAutoDiscovered ?? this.wakeMacsAutoDiscovered,
      wakeMacsUserEdited: wakeMacsUserEdited ?? this.wakeMacsUserEdited,
      discoveredWolMacs: discoveredWolMacs ?? this.discoveredWolMacs,
      powerCapabilities: powerCapabilities ?? this.powerCapabilities,
      canRequestInstall: canRequestInstall ?? this.canRequestInstall,
      streamHostId: identical(streamHostId, _unset)
          ? this.streamHostId
          : streamHostId as String?,
      canPairStream: canPairStream ?? this.canPairStream,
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
