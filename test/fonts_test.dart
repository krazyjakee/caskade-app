import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/pairing_sheet.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FontAssetEntry {
  const _FontAssetEntry({
    required this.family,
    required this.assetPath,
    required this.weight,
  });

  final String family;
  final String assetPath;
  final int? weight;
}

/// Parses `flutter: fonts:` entries from `pubspec.yaml` without adding extra
/// YAML dependencies.
List<_FontAssetEntry> _parsePubspecFonts(String pubspec) {
  final lines = const LineSplitter().convert(pubspec);
  final entries = <_FontAssetEntry>[];
  var inFlutter = false;
  var inFonts = false;
  String? currentFamily;
  String? currentAsset;
  int? currentWeight;

  void flushAsset() {
    final family = currentFamily;
    final asset = currentAsset;
    if (family != null && asset != null) {
      entries.add(
        _FontAssetEntry(
          family: family,
          assetPath: asset,
          weight: currentWeight,
        ),
      );
    }
    currentAsset = null;
    currentWeight = null;
  }

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    final indent = rawLine.length - rawLine.trimLeft().length;
    if (indent == 0) {
      flushAsset();
      inFlutter = trimmed == 'flutter:';
      inFonts = false;
      currentFamily = null;
      continue;
    }

    if (!inFlutter) continue;

    if (indent == 2) {
      flushAsset();
      inFonts = trimmed == 'fonts:';
      currentFamily = null;
      continue;
    }

    if (!inFonts) continue;

    if (trimmed.startsWith('- family:')) {
      flushAsset();
      currentFamily = trimmed.substring('- family:'.length).trim();
    } else if (trimmed.startsWith('- asset:')) {
      flushAsset();
      currentAsset = trimmed.substring('- asset:'.length).trim();
    } else if (trimmed.startsWith('weight:')) {
      currentWeight = int.parse(trimmed.substring('weight:'.length).trim());
    }
  }
  flushAsset();
  return entries;
}

/// Verifies TrueType (`00 01 00 00`) or OpenType (`OTTO`) sfnt magic bytes and
/// returns the `OS/2` table's `usWeightClass` when present.
int? _validateFontBinaryAndReadWeight(File file) {
  expect(file.existsSync(), isTrue, reason: 'Missing font file: ${file.path}');
  final bytes = file.readAsBytesSync();
  expect(
    bytes.length,
    greaterThan(10 * 1024),
    reason:
        'Font file unexpectedly small (${bytes.length} bytes): ${file.path}',
  );

  final isTrueType =
      bytes[0] == 0x00 &&
      bytes[1] == 0x01 &&
      bytes[2] == 0x00 &&
      bytes[3] == 0x00;
  final isOpenTypeCff =
      bytes[0] == 0x4F &&
      bytes[1] == 0x54 &&
      bytes[2] == 0x54 &&
      bytes[3] == 0x4F;
  expect(
    isTrueType || isOpenTypeCff,
    isTrue,
    reason:
        'Invalid TrueType/OpenType magic header in ${file.path}: '
        '${bytes.sublist(0, 4)}',
  );

  final data = ByteData.sublistView(bytes);
  final numTables = data.getUint16(4, Endian.big);
  expect(
    numTables,
    greaterThan(0),
    reason: 'Font table directory empty in ${file.path}',
  );

  for (var i = 0; i < numTables; i++) {
    final recordOffset = 12 + i * 16;
    if (recordOffset + 16 > bytes.length) break;
    final tag = ascii.decode(bytes.sublist(recordOffset, recordOffset + 4));
    if (tag == 'OS/2') {
      final tableOffset = data.getUint32(recordOffset + 8, Endian.big);
      if (tableOffset + 6 <= bytes.length) {
        return data.getUint16(tableOffset + 4, Endian.big);
      }
    }
  }
  return null;
}

TextStyle _resolvedStyle(WidgetTester tester, Finder textFinder) {
  final textWidget = tester.widget<Text>(textFinder);
  final element = tester.element(textFinder);
  final defaultStyle = DefaultTextStyle.of(element).style;
  return defaultStyle.merge(textWidget.style);
}

void main() {
  group('Bundled font assets & pubspec registration', () {
    test(
      'registers Oxanium, Inter, and JetBrainsMono with valid TTFs and OFL licences',
      () {
        final pubspecText = File('pubspec.yaml').readAsStringSync();
        expect(
          pubspecText,
          isNot(contains('google_fonts')),
          reason: 'Self-hosted fonts must not depend on web-font fetchers',
        );

        final fontEntries = _parsePubspecFonts(pubspecText);
        expect(fontEntries, isNotEmpty);

        final weightsByFamily = <String, Set<int>>{};
        for (final entry in fontEntries) {
          final file = File(entry.assetPath);
          final binaryWeight = _validateFontBinaryAndReadWeight(file);
          expect(
            entry.weight,
            isNotNull,
            reason: '${entry.assetPath} should declare an explicit weight',
          );
          if (binaryWeight != null) {
            expect(
              binaryWeight,
              entry.weight,
              reason:
                  '${entry.assetPath} OS/2 weight ($binaryWeight) != pubspec weight (${entry.weight})',
            );
          }
          weightsByFamily
              .putIfAbsent(entry.family, () => <int>{})
              .add(entry.weight!);
        }

        const expectedWeights = <int>{400, 500, 600, 700};
        expect(
          weightsByFamily.keys,
          containsAll(<String>[
            CaskadeTokens.fontDisplay,
            CaskadeTokens.fontSans,
            CaskadeTokens.fontMono,
          ]),
        );
        for (final family in <String>[
          CaskadeTokens.fontDisplay,
          CaskadeTokens.fontSans,
          CaskadeTokens.fontMono,
        ]) {
          expect(
            weightsByFamily[family],
            equals(expectedWeights),
            reason: '$family must register weights 400, 500, 600, and 700',
          );
        }

        const licenceFiles = <String>[
          'assets/fonts/LICENSE-oxanium',
          'assets/fonts/LICENSE-inter',
          'assets/fonts/LICENSE-jetbrains-mono',
        ];
        for (final path in licenceFiles) {
          final licenceFile = File(path);
          expect(
            licenceFile.existsSync(),
            isTrue,
            reason: 'Missing OFL licence file: $path',
          );
          final licenceText = licenceFile.readAsStringSync();
          expect(
            licenceText,
            contains('SIL Open Font License'),
            reason: '$path must contain the SIL Open Font License text',
          );
          expect(
            pubspecText,
            contains(path),
            reason: '$path should be bundled in pubspec.yaml assets',
          );
        }
      },
    );
  });

  group('CaskadeTheme typography', () {
    test('defines Caskade font family token constants', () {
      expect(CaskadeTokens.fontDisplay, 'Oxanium');
      expect(CaskadeTokens.fontSans, 'Inter');
      expect(CaskadeTokens.fontMono, 'JetBrainsMono');
    });

    test(
      'applies Inter by default and Oxanium on display, headline, and AppBar styles',
      () {
        final theme = CaskadeTheme.nexus();

        // Default body, label, and sub-title styles use Inter.
        expect(theme.textTheme.bodyLarge?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.bodyMedium?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.bodySmall?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.labelLarge?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.labelMedium?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.labelSmall?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.titleMedium?.fontFamily, CaskadeTokens.fontSans);
        expect(theme.textTheme.titleSmall?.fontFamily, CaskadeTokens.fontSans);

        // Display, headline, and large title styles use Oxanium.
        expect(
          theme.textTheme.displayLarge?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.displayMedium?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.displaySmall?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.headlineLarge?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.headlineMedium?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.headlineSmall?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.textTheme.titleLarge?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.appBarTheme.titleTextStyle?.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          theme.dialogTheme.titleTextStyle?.fontFamily,
          CaskadeTokens.fontDisplay,
        );

        // Control themes keep Inter.
        expect(
          theme.dialogTheme.contentTextStyle?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(theme.chipTheme.labelStyle?.fontFamily, CaskadeTokens.fontSans);
        expect(
          theme.snackBarTheme.contentTextStyle?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.inputDecorationTheme.hintStyle?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.navigationBarTheme.labelTextStyle?.resolve(const <WidgetState>{
            WidgetState.selected,
          })?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.navigationBarTheme.labelTextStyle
              ?.resolve(const <WidgetState>{})
              ?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.filledButtonTheme.style?.textStyle
              ?.resolve(const <WidgetState>{})
              ?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.outlinedButtonTheme.style?.textStyle
              ?.resolve(const <WidgetState>{})
              ?.fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          theme.textButtonTheme.style?.textStyle
              ?.resolve(const <WidgetState>{})
              ?.fontFamily,
          CaskadeTokens.fontSans,
        );

        // Helper styles use Oxanium and JetBrains Mono as specified.
        expect(
          CaskadeTheme.hudLabelStyle.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          CaskadeTheme.pairingCodeStyle.fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          CaskadeTheme.pairingCodeStyle.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        expect(CaskadeTheme.monoBadgeStyle.fontFamily, CaskadeTokens.fontMono);
        expect(CaskadeTheme.monoStyle.fontFamily, CaskadeTokens.fontMono);
      },
    );
  });

  group('Widget typography usage', () {
    testWidgets(
      'CodePairingSheet renders heading and 6-digit code in Oxanium with tabular figures',
      (tester) async {
        final session = CodePairingSession(
          deviceId: 'deck-1',
          deviceName: 'Living room TV',
          kind: DeviceKind.tv,
          os: DeviceOs.linux,
          code: '482917',
          expiresAt: DateTime(2030),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Scaffold(
              body: CodePairingSheet(
                session: session,
                onConfirm: () async {},
                onCancel: () async {},
              ),
            ),
          ),
        );

        final headingStyle = _resolvedStyle(
          tester,
          find.text('Pair with Living room TV'),
        );
        expect(headingStyle.fontFamily, CaskadeTokens.fontDisplay);

        final codeStyle = _resolvedStyle(tester, find.text('482 917'));
        expect(codeStyle.fontFamily, CaskadeTokens.fontDisplay);
        expect(
          codeStyle.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        final bodyStyle = _resolvedStyle(
          tester,
          find.textContaining('shows the same 6-digit code'),
        );
        expect(bodyStyle.fontFamily, CaskadeTokens.fontSans);
      },
    );

    testWidgets(
      'PairingLinkDialog renders pairing URI input in JetBrainsMono',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Scaffold(
              body: PairingLinkDialog(onSubmit: (_) async => null),
            ),
          ),
        );

        final textField = tester.widget<TextField>(find.byType(TextField));
        expect(textField.style?.fontFamily, CaskadeTokens.fontMono);
        expect(
          textField.decoration?.hintStyle?.fontFamily,
          CaskadeTokens.fontMono,
        );
      },
    );

    testWidgets(
      'LinkStatusBadge and GameStatusBadge render labels in JetBrainsMono',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: const Scaffold(
              body: Column(
                children: [
                  LinkStatusBadge(link: LinkQuality.lan),
                  LinkStatusBadge(link: LinkQuality.direct),
                  LinkStatusBadge(link: LinkQuality.relay),
                  LinkStatusBadge(link: LinkQuality.reconnecting),
                  LinkStatusBadge(link: LinkQuality.offline),
                  GameStatusBadge(status: GameStatus.installed),
                  GameStatusBadge(status: GameStatus.available),
                  GameStatusBadge(status: GameStatus.emulated),
                  GameStatusBadge(status: GameStatus.missing),
                  StartingStatusBadge(),
                  StoppingStatusBadge(),
                ],
              ),
            ),
          ),
        );

        for (final label in <String>[
          for (final link in LinkQuality.values) link.label,
          for (final status in GameStatus.values) status.label,
          'Starting…',
          'Stopping…',
        ]) {
          final style = _resolvedStyle(tester, find.text(label));
          expect(
            style.fontFamily,
            CaskadeTokens.fontMono,
            reason: 'Status badge "$label" must use JetBrainsMono',
          );
        }
      },
    );

    testWidgets(
      'Home renders display headings in Oxanium and body copy in Inter',
      (tester) async {
        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        expect(
          _resolvedStyle(
            tester,
            find.descendant(
              of: find.byType(AppBar),
              matching: find.text('Caskade'),
            ),
          ).fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          _resolvedStyle(tester, find.text('NOW PLAYING')).fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          _resolvedStyle(tester, find.text('Hades II')).fontFamily,
          CaskadeTokens.fontDisplay,
        );
        expect(
          _resolvedStyle(tester, find.text('Console mode')).fontFamily,
          CaskadeTokens.fontSans,
        );
        expect(
          _resolvedStyle(tester, find.text('LAN')).fontFamily,
          CaskadeTokens.fontMono,
        );

        await tester.scrollUntilVisible(
          find.text('Recently Played'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          _resolvedStyle(tester, find.text('Recently Played')).fontFamily,
          CaskadeTokens.fontDisplay,
        );
      },
    );
  });
}
