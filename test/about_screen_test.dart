import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/legal_notices.dart';
import 'package:caskade_app/screens/about_screen.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LegalNoticesBundle _fixtureBundle() {
  return LegalNoticesBundle(
    generatedBy: 'test-fixture',
    app: const AppLegalInfo(
      name: 'Caskade Companion',
      packageName: 'caskade_app',
      version: '0.1.0',
      buildNumber: '1',
      license: 'MIT',
      licenseText:
          'MIT License\n\nCopyright (c) 2026 Jake Cattrall\n\n'
          'Permission is hereby granted, free of charge, to any person.',
      repository: 'https://github.com/krazyjakee/caskade-app',
      privacyPolicyUrl:
          'https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md',
    ),
    groups: const [
      NoticeGroup(
        license: 'MIT',
        packages: [
          NoticePackage(
            name: 'flutter_rust_bridge',
            version: '2.13.0',
            ecosystem: NoticeEcosystem.dart,
            repository: 'https://github.com/fzyzcjy/flutter_rust_bridge',
            copyright: ['Copyright (c) 2021 fzyzcjy'],
          ),
        ],
      ),
      NoticeGroup(
        license: 'Apache-2.0 OR MIT',
        packages: [
          NoticePackage(
            name: 'iroh',
            version: '1.0.3',
            ecosystem: NoticeEcosystem.rust,
            repository: 'https://github.com/n0-computer/iroh',
            copyright: ['Copyright (c) 2024 n0, inc.'],
          ),
          NoticePackage(
            name: 'serde',
            version: '1.0.228',
            ecosystem: NoticeEcosystem.rust,
            repository: 'https://github.com/serde-rs/serde',
            copyright: ['Copyright (c) 2014 The Serde Developers'],
          ),
        ],
      ),
      NoticeGroup(
        license: 'OFL-1.1',
        packages: [
          NoticePackage(
            name: 'Oxanium',
            version: '',
            ecosystem: NoticeEcosystem.font,
            repository: 'https://github.com/sevmeyer/oxanium',
            copyright: ['Copyright 2019 The Oxanium Project Authors'],
          ),
        ],
      ),
    ],
    texts: const {
      'MIT': 'Permission is hereby granted, free of charge, to any person.',
      'Apache-2.0': 'Apache License, Version 2.0, January 2004.',
      'OFL-1.1': 'SIL Open Font License, Version 1.1.',
    },
    missingTexts: const [],
  );
}

void main() {
  group('assets/notices.generated.json', () {
    test('is valid JSON with MIT licence, Dart packages, and Rust crates', () {
      final file = File(legalNoticesAssetPath);
      expect(file.existsSync(), isTrue);

      final raw = file.readAsStringSync();
      expect(raw, isNot(contains('/root/')));
      expect(raw, isNot(contains('/home/')));

      final bundle = LegalNoticesBundle.parse(raw);
      expect(bundle.generatedBy, 'scripts/legal-notices.py');
      expect(bundle.missingTexts, isEmpty);

      // Version and build number match pubspec.yaml.
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final versionMatch = RegExp(
        r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([0-9]+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(versionMatch, isNotNull);
      expect(bundle.app.version, versionMatch!.group(1));
      expect(bundle.app.buildNumber, versionMatch.group(2));
      expect(bundle.app.name, 'Caskade Companion');
      expect(bundle.app.license, 'MIT');
      expect(bundle.app.licenseText, contains('MIT License'));
      expect(bundle.app.licenseText, contains('Copyright (c) 2026'));

      final dartNames = bundle.allPackages
          .where((e) => e.package.ecosystem == NoticeEcosystem.dart)
          .map((e) => e.package.name)
          .toSet();
      final rustNames = bundle.allPackages
          .where((e) => e.package.ecosystem == NoticeEcosystem.rust)
          .map((e) => e.package.name)
          .toSet();

      expect(
        dartNames,
        containsAll(<String>['flutter_rust_bridge', 'material_ui', 'flutter']),
      );
      expect(rustNames, containsAll(<String>['iroh', 'serde', 'tokio']));

      // Every package resolves at least one licence text.
      for (final entry in bundle.allPackages) {
        expect(
          bundle.licenseTextsFor(entry.license),
          isNotEmpty,
          reason:
              'Expected licence text for ${entry.package.name} (${entry.license})',
        );
      }
    });
  });

  group('Store privacy documentation', () {
    test('PRIVACY.md and STORE-PRIVACY.md document required disclosures', () {
      final privacy = File('docs/PRIVACY.md').readAsStringSync();
      expect(privacy, contains('collects no personal data'));
      expect(privacy, contains('_caskade._udp'));
      expect(privacy, contains('iOS Keychain'));
      expect(privacy, contains('Android Keystore'));

      final store = File('docs/STORE-PRIVACY.md').readAsStringSync();
      expect(store, contains('Data Not Collected'));
      expect(store, contains('Google Play'));
      expect(store, contains('NSLocalNetworkUsageDescription'));
      expect(store, contains('NSBonjourServices'));
      expect(store, contains('_caskade._udp'));
      expect(store, contains('NSCameraUsageDescription'));
    });
  });

  group('AboutScreen', () {
    testWidgets(
      'displays version, privacy policy, MIT licence, and browsable third-party notices',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: AboutScreen(loader: () async => _fixtureBundle()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Caskade Companion'), findsOneWidget);
        expect(find.text('Version 0.1.0 (build 1)'), findsOneWidget);
        expect(find.text('No telemetry'), findsOneWidget);
        expect(find.text('MIT licence'), findsOneWidget);

        // Open full Privacy Policy sheet.
        await tester.tap(find.text('Read full privacy policy…'));
        await tester.pumpAndSettle();
        expect(find.text('Zero telemetry, zero cloud'), findsOneWidget);
        expect(find.text('Permissions'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Open MIT licence sheet.
        await tester.tap(find.text('View MIT licence…'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Copyright (c) 2026 Jake Cattrall'),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Filter to Fonts and verify bundled font entry renders cleanly.
        final fontsChip = find.widgetWithText(ChoiceChip, 'Fonts (1)');
        await tester.ensureVisible(fontsChip);
        await tester.pumpAndSettle();
        await tester.tap(fontsChip);
        await tester.pumpAndSettle();
        expect(find.text('Oxanium'), findsOneWidget);
        expect(find.text('iroh 1.0.3'), findsNothing);

        // Switch back to All and search for Rust crate `iroh`.
        final allChip = find.widgetWithText(ChoiceChip, 'All (4)');
        await tester.ensureVisible(allChip);
        await tester.pumpAndSettle();
        await tester.tap(allChip);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'iroh');
        await tester.pumpAndSettle();

        final irohTile = find.text('iroh 1.0.3');
        await tester.ensureVisible(irohTile);
        await tester.pumpAndSettle();
        expect(irohTile, findsOneWidget);
        expect(find.text('serde 1.0.228'), findsNothing);

        // Tap entry to expand and verify copyright + licence texts appear.
        await tester.tap(irohTile);
        await tester.pumpAndSettle();
        expect(find.text('Copyright (c) 2024 n0, inc.'), findsOneWidget);
        expect(
          find.text('https://github.com/n0-computer/iroh'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Apache License, Version 2.0'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping About on DevicesScreen navigates to AboutScreen with bundled notices',
      (tester) async {
        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('About Caskade Companion'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('About Caskade Companion'));
        await tester.pumpAndSettle();

        final bundled = LegalNoticesBundle.parse(
          File('assets/notices.generated.json').readAsStringSync(),
        );
        expect(find.text('About'), findsOneWidget);
        expect(find.text('Caskade Companion'), findsOneWidget);
        expect(find.text(bundled.app.formattedVersion), findsOneWidget);
        expect(find.text('Third-party licences'), findsOneWidget);
      },
    );
  });
}
