import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/screens/about_screen.dart';
import 'package:caskade_app/state/appearance_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:caskade_app/theme/nexus_backdrop.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/hud_panel.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('WCAG contrast & CaskadePalette tokens', () {
    test('computes WCAG 2.1 contrast ratios accurately', () {
      expect(
        contrastRatio(CaskadeTokens.white, CaskadeTokens.pureBlack),
        closeTo(21.0, 0.01),
      );
      expect(
        contrastRatio(CaskadeTokens.indigo, CaskadeTokens.indigo),
        closeTo(1.0, 0.001),
      );
      expect(
        contrastRatio(CaskadeTokens.accent, CaskadeTokens.surfaceBase),
        greaterThanOrEqualTo(kCaskadeMinAccentContrast),
      );
    });

    test(
      'every built-in theme preset meets >= 3:1 accent contrast and readable text on all surfaces',
      () {
        for (final preset in CaskadeThemePreset.values) {
          final palette = CaskadePalette.forPreset(preset);
          final onBase = contrastRatio(palette.accent, palette.surfaceBase);
          final onRaised = contrastRatio(
            palette.accent,
            palette.surfaceRaisedSolid,
          );
          final fgOnAccent = contrastRatio(palette.accentFg, palette.accent);

          expect(
            onBase,
            greaterThanOrEqualTo(kCaskadeMinAccentContrast),
            reason: '${preset.label} accent on surfaceBase must be >= 3:1',
          );
          expect(
            onRaised,
            greaterThanOrEqualTo(kCaskadeMinAccentContrast),
            reason:
                '${preset.label} accent on surfaceRaisedSolid must be >= 3:1',
          );
          expect(
            fgOnAccent,
            greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
            reason: '${preset.label} accentFg on accent must be >= 4.5:1',
          );

          for (final surface in <Color>[
            palette.surfaceBase,
            palette.surfaceRaisedSolid,
            palette.surfaceOverlay,
          ]) {
            expect(
              contrastRatio(palette.fg, surface),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.label} fg must meet WCAG AA (4.5:1)',
            );
            expect(
              contrastRatio(palette.fgMuted, surface),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.label} fgMuted must meet WCAG AA (4.5:1)',
            );
            expect(
              contrastRatio(palette.fgSubtle, surface),
              greaterThanOrEqualTo(3.0),
              reason: '${preset.label} fgSubtle must meet >= 3:1',
            );
          }
        }
      },
    );

    test(
      'every curated accent swatch meets >= 3:1 contrast on both surfaces across all 4 themes',
      () {
        expect(CaskadeTokens.accentSwatches, isNotEmpty);

        for (final preset in CaskadeThemePreset.values) {
          final palette = CaskadePalette.forPreset(preset);
          for (final swatch in CaskadeTokens.accentSwatches) {
            final rawOnBase = contrastRatio(swatch.color, palette.surfaceBase);
            final rawOnRaised = contrastRatio(
              swatch.color,
              palette.surfaceRaisedSolid,
            );
            expect(
              rawOnBase,
              greaterThanOrEqualTo(kCaskadeMinAccentContrast),
              reason:
                  '${swatch.label} raw swatch on ${preset.label} surfaceBase '
                  '($rawOnBase) must be >= 3:1',
            );
            expect(
              rawOnRaised,
              greaterThanOrEqualTo(kCaskadeMinAccentContrast),
              reason:
                  '${swatch.label} raw swatch on ${preset.label} '
                  'surfaceRaisedSolid ($rawOnRaised) must be >= 3:1',
            );

            final derived = ensureAccessibleAccent(swatch.color, palette);
            expect(
              contrastRatio(derived.accent, palette.surfaceBase),
              greaterThanOrEqualTo(kCaskadeMinAccentContrast),
            );
            expect(
              contrastRatio(derived.accent, palette.surfaceRaisedSolid),
              greaterThanOrEqualTo(kCaskadeMinAccentContrast),
            );
            expect(
              contrastRatio(derived.accentFg, derived.accent),
              greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
              reason:
                  '${swatch.label} accentFg on ${preset.label} must be >= 4.5:1',
            );
          }
        }
      },
    );

    test(
      'ensureAccessibleAccent lightens dark colours on dark themes and darkens pale colours on Engage',
      () {
        const veryDarkBlue = Color(0xFF1A1F4A);
        for (final preset in <CaskadeThemePreset>[
          CaskadeThemePreset.nexus,
          CaskadeThemePreset.cobalt,
          CaskadeThemePreset.emerald,
        ]) {
          final palette = CaskadePalette.forPreset(preset);
          final result = ensureAccessibleAccent(veryDarkBlue, palette);
          expect(result.wasAdjusted, isTrue);
          expect(
            contrastRatio(result.accent, palette.surfaceBase),
            greaterThanOrEqualTo(kCaskadeMinAccentContrast),
          );
          expect(
            contrastRatio(result.accent, palette.surfaceRaisedSolid),
            greaterThanOrEqualTo(kCaskadeMinAccentContrast),
          );
          expect(
            contrastRatio(result.accentFg, result.accent),
            greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
          );
        }

        const paleYellow = Color(0xFFFFE14D);
        final engageResult = ensureAccessibleAccent(
          paleYellow,
          CaskadePalette.engage,
        );
        expect(engageResult.wasAdjusted, isTrue);
        expect(
          contrastRatio(engageResult.accent, CaskadePalette.engage.surfaceBase),
          greaterThanOrEqualTo(kCaskadeMinAccentContrast),
        );
        expect(
          contrastRatio(
            engageResult.accent,
            CaskadePalette.engage.surfaceRaisedSolid,
          ),
          greaterThanOrEqualTo(kCaskadeMinAccentContrast),
        );
        expect(
          contrastRatio(engageResult.accentFg, engageResult.accent),
          greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
        );
      },
    );

    test(
      'CaskadeTheme.build preserves bundled font families across all presets',
      () {
        for (final preset in CaskadeThemePreset.values) {
          final theme = CaskadeTheme.build(preset: preset);
          expect(theme.brightness, preset.brightness);
          expect(
            theme.textTheme.bodyMedium?.fontFamily,
            CaskadeTokens.fontSans,
          );
          expect(
            theme.textTheme.headlineMedium?.fontFamily,
            CaskadeTokens.fontDisplay,
          );
          expect(
            theme.appBarTheme.titleTextStyle?.fontFamily,
            CaskadeTokens.fontDisplay,
          );
          expect(theme.extension<CaskadePalette>()?.preset, preset);
        }
      },
    );

    test(
      'AppearanceSettings serialises and AppearanceController invokes onPersist',
      () {
        final persisted = <AppearanceSettings>[];
        final controller = AppearanceController(onPersist: persisted.add);
        addTearDown(controller.dispose);

        controller.setPreset(CaskadeThemePreset.engage);
        controller.setCustomAccent(CaskadeTokens.accentSwatches.first.color);
        controller.setCompactDensity(true);
        controller.setReduceEffects(true);

        expect(persisted, hasLength(4));
        final restored = AppearanceSettings.fromJson(
          controller.settings.toJson(),
        );
        expect(restored, equals(controller.settings));
        expect(restored.preset, CaskadeThemePreset.engage);
        expect(restored.isCompact, isTrue);
        expect(restored.reduceEffects, isTrue);

        controller.resetToDefaults();
        expect(controller.preset, CaskadeThemePreset.nexus);
        expect(controller.customAccent, isNull);
        expect(controller.isCompact, isFalse);
        expect(controller.reduceEffects, isFalse);
      },
    );
  });

  group('Theme switching, density, and reduced-effects widgets', () {
    testWidgets(
      'switching presets updates brightness, CaskadePalette, HudPanel, and NexusBackdrop',
      (tester) async {
        final controller = AppearanceController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return MaterialApp(
                theme: CaskadeTheme.fromPalette(controller.palette),
                home: const NexusBackdrop(
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                    body: Center(
                      child: HudPanel(
                        highlighted: true,
                        showCorners: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Panel probe'),
                            LinkStatusBadge(link: LinkQuality.lan),
                            GameStatusBadge(status: GameStatus.installed),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );

        for (final preset in CaskadeThemePreset.values) {
          controller.setPreset(preset);
          await tester.pumpAndSettle();

          final expected = CaskadePalette.forPreset(preset);
          final probeContext = tester.element(find.text('Panel probe'));
          expect(Theme.of(probeContext).brightness, expected.brightness);
          expect(
            CaskadePalette.of(probeContext).surfaceBase,
            expected.surfaceBase,
          );
          expect(
            CaskadePalette.of(probeContext).surfaceRaised,
            expected.surfaceRaised,
          );

          final backdropColorBox = tester.widget<ColoredBox>(
            find
                .descendant(
                  of: find.byType(NexusBackdrop),
                  matching: find.byType(ColoredBox),
                )
                .first,
          );
          expect(backdropColorBox.color, expected.surfaceBase);

          final panelMaterial = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(HudPanel),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(panelMaterial.color, expected.surfaceRaised);

          // Engage has glowStrength == 0 and no HUD grid, so no backdrop CustomPaint.
          final backdropCustomPaints = find.descendant(
            of: find.byType(NexusBackdrop),
            matching: find.byKey(NexusBackdrop.effectsKey),
          );
          if (preset == CaskadeThemePreset.engage) {
            expect(backdropCustomPaints, findsNothing);
          } else {
            expect(backdropCustomPaints, findsOneWidget);
          }

          // Only Nexus draws HUD corner brackets on HudPanel.
          final panelCorners = find.descendant(
            of: find.byType(HudPanel),
            matching: find.byKey(HudPanel.cornersKey),
          );
          if (preset == CaskadeThemePreset.nexus) {
            expect(panelCorners, findsOneWidget);
          } else {
            expect(panelCorners, findsNothing);
          }
        }
      },
    );

    testWidgets(
      'compact density and reduced-effects update CaskadePalette, padding, and backdrop painting',
      (tester) async {
        final controller = AppearanceController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return MaterialApp(
                theme: CaskadeTheme.fromPalette(controller.palette),
                home: const NexusBackdrop(
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                    body: HudPanel(
                      highlighted: true,
                      showCorners: true,
                      child: Text('Effects probe'),
                    ),
                  ),
                ),
              );
            },
          ),
        );

        // Comfortable + effects enabled on Nexus.
        var ctx = tester.element(find.text('Effects probe'));
        expect(CaskadePalette.of(ctx).isCompact, isFalse);
        expect(Theme.of(ctx).visualDensity, VisualDensity.standard);
        expect(
          find.descendant(
            of: find.byType(NexusBackdrop),
            matching: find.byKey(NexusBackdrop.effectsKey),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(HudPanel),
            matching: find.byKey(HudPanel.cornersKey),
          ),
          findsOneWidget,
        );
        var panelPadding = tester.widget<Padding>(
          find
              .descendant(
                of: find.byType(HudPanel),
                matching: find.byType(Padding),
              )
              .first,
        );
        expect(panelPadding.padding, const EdgeInsets.all(16));

        // Toggle compact density and reduced effects.
        controller.setCompactDensity(true);
        controller.setReduceEffects(true);
        await tester.pumpAndSettle();

        ctx = tester.element(find.text('Effects probe'));
        expect(CaskadePalette.of(ctx).isCompact, isTrue);
        expect(CaskadePalette.of(ctx).reduceEffects, isTrue);
        expect(Theme.of(ctx).visualDensity, VisualDensity.compact);
        expect(
          find.descendant(
            of: find.byType(NexusBackdrop),
            matching: find.byKey(NexusBackdrop.effectsKey),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(HudPanel),
            matching: find.byKey(HudPanel.cornersKey),
          ),
          findsNothing,
        );
        panelPadding = tester.widget<Padding>(
          find
              .descendant(
                of: find.byType(HudPanel),
                matching: find.byType(Padding),
              )
              .first,
        );
        expect(panelPadding.padding, const EdgeInsets.all(12));
      },
    );

    testWidgets(
      'CaskadePalette.of falls back gracefully to Nexus outside CaskadeTheme',
      (tester) async {
        late CaskadePalette resolved;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                resolved = CaskadePalette.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(resolved, equals(CaskadePalette.nexus));
      },
    );
  });

  group('CaskadeApp Appearance sheet end-to-end flow', () {
    testWidgets(
      'opens Appearance sheet, applies Engage + custom accent + compact + reduced effects, and renders all tabs cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final appearance = AppearanceController();
        addTearDown(appearance.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            appearanceController: appearance,
          ),
        );
        await tester.pumpAndSettle();

        // Open Appearance sheet from AppBar.
        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();

        expect(find.text('Appearance'), findsOneWidget);
        expect(find.text('Nexus'), findsOneWidget);
        expect(find.text('Cobalt'), findsOneWidget);
        expect(find.text('Emerald'), findsOneWidget);
        expect(find.text('Engage'), findsOneWidget);

        // Select Engage light theme.
        await tester.tap(find.text('Engage'));
        await tester.pumpAndSettle();
        expect(appearance.preset, CaskadeThemePreset.engage);

        // Select Cyan custom accent swatch.
        await tester.tap(find.byTooltip('Cyan'));
        await tester.pumpAndSettle();
        expect(appearance.customAccent, isNotNull);
        expect(
          appearance.activeAccentMinContrast,
          greaterThanOrEqualTo(kCaskadeMinAccentContrast),
        );

        // Scroll to Layout & effects toggles and enable both.
        final sheetScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('Reduced effects'),
          200,
          scrollable: sheetScrollable,
        );
        await tester.tap(find.text('Compact density'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reduced effects'));
        await tester.pumpAndSettle();

        expect(appearance.isCompact, isTrue);
        expect(appearance.reduceEffects, isTrue);

        // Close sheet.
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Verify active light theme & palette on Home.
        final homeContext = tester.element(find.text('NOW PLAYING'));
        expect(Theme.of(homeContext).brightness, Brightness.light);
        expect(
          CaskadePalette.of(homeContext).preset,
          CaskadeThemePreset.engage,
        );
        expect(CaskadePalette.of(homeContext).isCompact, isTrue);
        expect(CaskadePalette.of(homeContext).reduceEffects, isTrue);

        // Visit every tab and ensure zero exceptions or overflows.
        for (final tab in <String>['Library', 'Remote', 'Devices']) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        // Open About screen under Engage light theme too.
        final aboutTile = find.text('About Caskade Companion');
        await tester.scrollUntilVisible(
          aboutTile,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(aboutTile);
        await tester.pumpAndSettle();
        await tester.tap(aboutTile);
        await tester.pumpAndSettle();
        expect(find.byType(AboutScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Pop back and switch through Cobalt & Emerald with zero issues.
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cobalt'));
        await tester.pumpAndSettle();
        expect(appearance.preset, CaskadeThemePreset.cobalt);

        await tester.tap(find.text('Theme default'));
        await tester.pumpAndSettle();
        expect(appearance.customAccent, isNull);

        await tester.tap(find.text('Emerald'));
        await tester.pumpAndSettle();
        expect(appearance.preset, CaskadeThemePreset.emerald);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
