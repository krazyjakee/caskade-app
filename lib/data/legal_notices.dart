import 'dart:convert';

import 'package:flutter/services.dart';

/// Asset path for the generated third-party legal notices bundle.
const String legalNoticesAssetPath = 'assets/notices.generated.json';

/// Plain-English summary shown on the About screen.
const String caskadePrivacyPolicySummary =
    'Caskade Companion collects no personal data, runs no analytics or crash '
    'trackers, and uses no cloud servers or accounts. It speaks directly with '
    'the Caskade computers you pair on your own network.';

/// Structured section of the offline in-app Privacy Policy (mirrors
/// `docs/PRIVACY.md`).
class PrivacyPolicySection {
  const PrivacyPolicySection({required this.heading, required this.body});

  final String heading;
  final String body;
}

/// Complete offline Privacy Policy displayed in-app.
const List<PrivacyPolicySection> caskadePrivacyPolicySections = [
  PrivacyPolicySection(
    heading: 'Zero telemetry, zero cloud',
    body:
        'Caskade Companion does not collect, store, sell, or share any '
        'personal information, usage analytics, advertising identifiers, or '
        'diagnostic telemetry. There is no Caskade account and no central '
        'cloud service.',
  ),
  PrivacyPolicySection(
    heading: 'What stays on your device',
    body:
        'Your device identity key (ed25519) and per-device pairing grants are '
        'stored strictly inside your operating system keychain (iOS Keychain '
        'or Android Keystore). Paired device metadata and the library view '
        'fetched from your own Caskade computer stay local to your device.',
  ),
  PrivacyPolicySection(
    heading: 'How devices communicate',
    body:
        'Caskade discovers nearby instances on your local network using mDNS '
        '(_caskade._udp) and connects over end-to-end encrypted iroh QUIC and '
        'TLS 1.3 streams (caskade/sync/1). If you opt in to remote relay '
        'routing on your host computer, only end-to-end encrypted traffic '
        'passes through the relay.',
  ),
  PrivacyPolicySection(
    heading: 'Permissions',
    body:
        'Local network access is used solely to find and control your paired '
        'Caskade computers. When you scan a pairing QR code, camera frames '
        'are processed exclusively on-device to decode the pairing link and '
        'are never saved or transmitted.',
  ),
  PrivacyPolicySection(
    heading: 'Removing your data',
    body:
        'You can revoke a pairing at any time with Forget on the Devices '
        'screen. Uninstalling Caskade Companion removes all locally stored '
        'data and pairing credentials from your device.',
  ),
];

/// Ecosystem category for a third-party dependency in `notices.generated.json`.
enum NoticeEcosystem {
  dart('Flutter & Dart', 'Dart'),
  rust('Rust', 'Rust'),
  font('Fonts', 'Font'),
  other('Other', 'Other');

  const NoticeEcosystem(this.filterLabel, this.badgeLabel);

  final String filterLabel;
  final String badgeLabel;

  static NoticeEcosystem fromKey(String raw) {
    return switch (raw.toLowerCase()) {
      'dart' => NoticeEcosystem.dart,
      'rust' => NoticeEcosystem.rust,
      'font' => NoticeEcosystem.font,
      _ => NoticeEcosystem.other,
    };
  }
}

/// Metadata and MIT licence text for Caskade Companion itself.
class AppLegalInfo {
  const AppLegalInfo({
    required this.name,
    required this.packageName,
    required this.version,
    required this.buildNumber,
    required this.license,
    required this.licenseText,
    required this.repository,
    required this.privacyPolicyUrl,
  });

  factory AppLegalInfo.fromJson(Map<String, Object?> json) {
    return AppLegalInfo(
      name: _string(json['name'], fallback: 'Caskade Companion'),
      packageName: _string(json['packageName'], fallback: 'caskade_app'),
      version: _string(json['version']),
      buildNumber: _string(json['buildNumber']),
      license: _string(json['license'], fallback: 'MIT'),
      licenseText: _string(json['licenseText']),
      repository: _string(json['repository']),
      privacyPolicyUrl: _string(json['privacyPolicyUrl']),
    );
  }

  final String name;
  final String packageName;
  final String version;
  final String buildNumber;
  final String license;
  final String licenseText;
  final String repository;
  final String privacyPolicyUrl;

  /// Human-readable version and build string (e.g. `Version 0.1.0 (build 1)`).
  String get formattedVersion {
    if (buildNumber.isEmpty) return 'Version $version';
    return 'Version $version (build $buildNumber)';
  }
}

/// Single third-party Dart package, Rust crate, or bundled font entry.
class NoticePackage {
  const NoticePackage({
    required this.name,
    required this.version,
    required this.ecosystem,
    required this.repository,
    required this.copyright,
    this.notice,
  });

  factory NoticePackage.fromJson(Map<String, Object?> json) {
    final rawCopyright = json['copyright'];
    final copyright = <String>[
      if (rawCopyright is List<Object?>)
        for (final item in rawCopyright)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final rawNotice = json['notice'];
    return NoticePackage(
      name: _string(json['name']),
      version: _string(json['version']),
      ecosystem: NoticeEcosystem.fromKey(_string(json['ecosystem'])),
      repository: _string(json['repository']),
      copyright: List<String>.unmodifiable(copyright),
      notice: rawNotice is String && rawNotice.trim().isNotEmpty
          ? rawNotice.trim()
          : null,
    );
  }

  final String name;
  final String version;
  final NoticeEcosystem ecosystem;
  final String repository;
  final List<String> copyright;
  final String? notice;
}

/// Group of third-party packages sharing the same normalised SPDX expression.
class NoticeGroup {
  const NoticeGroup({required this.license, required this.packages});

  factory NoticeGroup.fromJson(Map<String, Object?> json) {
    final rawPackages = json['packages'];
    final packages = <NoticePackage>[
      if (rawPackages is List<Object?>)
        for (final item in rawPackages)
          if (item is Map<String, Object?>) NoticePackage.fromJson(item),
    ];
    return NoticeGroup(
      license: _string(json['license'], fallback: 'Unknown'),
      packages: List<NoticePackage>.unmodifiable(packages),
    );
  }

  final String license;
  final List<NoticePackage> packages;
}

/// Flattened third-party package paired with its SPDX licence expression.
class NoticePackageEntry {
  const NoticePackageEntry({required this.package, required this.license});

  final NoticePackage package;
  final String license;

  /// Stable identifier for expansion state in UI lists.
  String get key =>
      '${package.ecosystem.name}:${package.name}:${package.version}';
}

/// Resolved SPDX term and its verbatim licence text.
class LicenseTermText {
  const LicenseTermText({required this.term, required this.text});

  final String term;
  final String text;
}

/// Parsed representation of `assets/notices.generated.json`.
class LegalNoticesBundle {
  LegalNoticesBundle({
    required this.generatedBy,
    required this.app,
    required List<NoticeGroup> groups,
    required Map<String, String> texts,
    required List<String> missingTexts,
  }) : groups = List<NoticeGroup>.unmodifiable(groups),
       texts = Map<String, String>.unmodifiable(texts),
       missingTexts = List<String>.unmodifiable(missingTexts);

  factory LegalNoticesBundle.fromJson(Map<String, Object?> json) {
    final rawApp = json['app'];
    final app = rawApp is Map<String, Object?>
        ? AppLegalInfo.fromJson(rawApp)
        : const AppLegalInfo(
            name: 'Caskade Companion',
            packageName: 'caskade_app',
            version: '0.0.0',
            buildNumber: '0',
            license: 'MIT',
            licenseText: '',
            repository: '',
            privacyPolicyUrl: '',
          );

    final rawGroups = json['groups'];
    final groups = <NoticeGroup>[
      if (rawGroups is List<Object?>)
        for (final item in rawGroups)
          if (item is Map<String, Object?>) NoticeGroup.fromJson(item),
    ];

    final rawTexts = json['texts'];
    final texts = <String, String>{};
    if (rawTexts is Map<String, Object?>) {
      for (final entry in rawTexts.entries) {
        if (entry.value is String) {
          texts[entry.key] = entry.value! as String;
        }
      }
    }

    final rawMissing = json['missingTexts'];
    final missing = <String>[
      if (rawMissing is List<Object?>)
        for (final item in rawMissing)
          if (item is String) item,
    ];

    return LegalNoticesBundle(
      generatedBy: _string(json['generatedBy']),
      app: app,
      groups: groups,
      texts: texts,
      missingTexts: missing,
    );
  }

  factory LegalNoticesBundle.parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Legal notices JSON root must be an object.');
    }
    return LegalNoticesBundle.fromJson(decoded);
  }

  final String generatedBy;
  final AppLegalInfo app;
  final List<NoticeGroup> groups;
  final Map<String, String> texts;
  final List<String> missingTexts;

  /// All third-party packages flattened and sorted alphabetically.
  late final List<NoticePackageEntry> allPackages = _buildAllPackages();

  List<NoticePackageEntry> _buildAllPackages() {
    final entries = <NoticePackageEntry>[
      for (final group in groups)
        for (final pkg in group.packages)
          NoticePackageEntry(package: pkg, license: group.license),
    ];
    entries.sort((a, b) {
      final byName = a.package.name.toLowerCase().compareTo(
        b.package.name.toLowerCase(),
      );
      if (byName != 0) return byName;
      final byEco = a.package.ecosystem.index.compareTo(
        b.package.ecosystem.index,
      );
      if (byEco != 0) return byEco;
      return a.package.version.compareTo(b.package.version);
    });
    return List<NoticePackageEntry>.unmodifiable(entries);
  }

  /// Number of third-party entries in a given ecosystem.
  int countForEcosystem(NoticeEcosystem ecosystem) {
    var count = 0;
    for (final entry in allPackages) {
      if (entry.package.ecosystem == ecosystem) count++;
    }
    return count;
  }

  /// Resolve the individual SPDX licence texts referenced by [expression].
  List<LicenseTermText> licenseTextsFor(String expression) {
    final cleaned = expression
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .replaceAll('/', ' OR ');
    final rawTerms = cleaned
        .trim()
        .split(RegExp(r'\s+(?:OR|AND)\s+'))
        .map((part) => part.trim().replaceAll(RegExp(r'\s+'), ' '))
        .where((part) => part.isNotEmpty);

    final seen = <String>{};
    final resolved = <LicenseTermText>[];
    for (final term in rawTerms) {
      if (!seen.add(term)) continue;
      final text = texts[term];
      if (text != null && text.isNotEmpty) {
        resolved.add(LicenseTermText(term: term, text: text));
      }
    }
    return resolved;
  }
}

/// Loader signature so [AboutScreen] can inject fixture bundles in tests.
typedef LegalNoticesLoader = Future<LegalNoticesBundle> Function();

/// Loads and parses `assets/notices.generated.json` from the app asset bundle.
Future<LegalNoticesBundle> loadBundledLegalNotices({
  AssetBundle? bundle,
}) async {
  final data = await (bundle ?? rootBundle).load(legalNoticesAssetPath);
  final source = utf8.decode(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  return LegalNoticesBundle.parse(source);
}

String _string(Object? value, {String fallback = ''}) {
  return value is String ? value : fallback;
}
