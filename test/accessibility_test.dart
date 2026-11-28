import 'dart:async';
import 'dart:typed_data';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/legal_notices.dart';
import 'package:caskade_app/data/thumbnail_cache.dart';
import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/platform/deep_link_handler.dart';
import 'package:caskade_app/platform/qr_scanner_bridge.dart';
import 'package:caskade_app/screens/about_screen.dart';
import 'package:caskade_app/screens/game_detail_screen.dart';
import 'package:caskade_app/state/appearance_controller.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:caskade_app/theme/nexus_backdrop.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_cover.dart';
import 'package:caskade_app/widgets/hud_panel.dart';
import 'package:caskade_app/widgets/identity_recovery_dialog.dart';
import 'package:caskade_app/widgets/keyboard_entry_sheet.dart';
import 'package:caskade_app/widgets/launch_wait_banner.dart';
import 'package:caskade_app/widgets/pairing_sheet.dart';
import 'package:caskade_app/widgets/qr_scanner_sheet.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:caskade_app/widgets/stop_game_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeQrBridge implements QrScannerBridge {
  _FakeQrBridge(this.permissionState);

  final CameraPermissionState permissionState;
  final StreamController<String> _codes = StreamController<String>.broadcast();

  @override
  Stream<String> get scannedCodes => _codes.stream;

  @override
  Future<CameraPermissionState> checkCameraPermission() async =>
      permissionState;

  @override
  Future<CameraPermissionState> requestCameraPermission() async =>
      permissionState;

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}

  @override
  Future<bool> openAppSettings() async => true;

  @override
  void dispose() {
    unawaited(_codes.close());
  }
}

/// 1x1 valid transparent PNG for testing image fade behaviour offline.
final Uint8List _samplePng = Uint8List.fromList(const <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x60,
  0x60,
  0x60,
  0x60,
  0x00,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0xA5,
  0xF6,
  0x45,
  0x40,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

LegalNoticesBundle _sampleNoticesBundle() {
  return LegalNoticesBundle(
    generatedBy: 'accessibility-test',
    app: const AppLegalInfo(
      name: 'Caskade Companion',
      packageName: 'caskade_app',
      version: '0.1.0',
      buildNumber: '1',
      license: 'MIT',
      licenseText: 'MIT License\n\nCopyright (c) 2026 Caskade',
      repository: 'https://github.com/krazyjakee/caskade-app',
      privacyPolicyUrl:
          'https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md',
    ),
    groups: const <NoticeGroup>[
      NoticeGroup(
        license: 'MIT',
        packages: <NoticePackage>[
          NoticePackage(
            name: 'material_ui',
            version: '1.11.1',
            ecosystem: NoticeEcosystem.dart,
            repository: 'https://pub.dev/packages/material_ui',
            copyright: <String>['Copyright (c) 2026 Contributors'],
          ),
        ],
      ),
      NoticeGroup(
        license: 'Apache-2.0 OR MIT',
        packages: <NoticePackage>[
          NoticePackage(
            name: 'iroh',
            version: '1.0.3',
            ecosystem: NoticeEcosystem.rust,
            repository: 'https://github.com/n0-computer/iroh',
            copyright: <String>['Copyright (c) 2024 n0, inc.'],
          ),
        ],
      ),
    ],
    texts: const <String, String>{
      'MIT': 'Permission is hereby granted, free of charge.',
      'Apache-2.0': 'Apache License, Version 2.0.',
    },
    missingTexts: const <String>[],
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
}

Future<void> _pumpAppWithAccessibility(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  bool boldText = false,
  bool highContrast = false,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
  AppearanceController? appearanceController,
}) async {
  _setViewport(tester, size);
  final controller =
      appearanceController ??
      AppearanceController(initial: AppearanceSettings(locale: locale));
  if (appearanceController == null) {
    addTearDown(controller.dispose);
  }
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        boldText: boldText,
        highContrast: highContrast,
        disableAnimations: disableAnimations,
      ),
      child: CaskadeApp(
        transport: DemoCompanionTransport(),
        appearanceController: controller,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('VoiceOver & TalkBack semantics and tap target guidelines', () {
    testWidgets(
      'primary tabs pass androidTapTargetGuideline and labeledTapTargetGuideline with clean ellipsis-free semantics',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await _pumpAppWithAccessibility(tester, size: const Size(390, 844));
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          // Home tab: verify Appearance button has ellipsis-free semantic name,
          // active instance chip announces both name and link state, Stop button
          // announces game title without ellipsis, and guidelines pass.
          expect(find.semantics.byLabel('Appearance'), findsOneWidget);
          expect(
            find.semantics.byLabel('Living room TV, LAN. Open Devices'),
            findsOneWidget,
          );
          expect(
            find.semantics.byLabel('Connection status: LAN. Open Devices'),
            findsOneWidget,
          );
          expect(find.semantics.byLabel('Stop Hades II'), findsOneWidget);
          // Decorative cover monogram "H2" must be excluded from semantics.
          expect(find.semantics.byLabel('H2'), findsNothing);

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          // Library tab: sort button, filter chips, game cards, favourite toggle,
          // and Play/Stop buttons meet tap target & label guidelines.
          await tester.tap(find.text('Library'));
          await tester.pumpAndSettle();

          expect(find.semantics.byLabel('Sort library'), findsOneWidget);
          expect(find.semantics.byLabel('Stop Hades II'), findsOneWidget);
          expect(find.semantics.byLabel('Play Celeste'), findsOneWidget);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          // Game Detail screen: favourite toggle, headings, and stop button.
          await tester.tap(find.text('Hades II').first);
          await tester.pumpAndSettle();

          expect(find.byType(GameDetailScreen), findsOneWidget);
          expect(find.semantics.byLabel('Stop Hades II'), findsOneWidget);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();

          // Remote tab (portrait): every D-pad, trigger, bumper, face, Guide,
          // View, Menu, and Keyboard button has crisp localized semantics
          // without trailing ellipses and meets tap target guidelines.
          await tester.tap(find.text('Remote'));
          await tester.pumpAndSettle();

          for (final label in const <String>[
            'Page up',
            'Page down',
            'Previous tab',
            'Next tab',
            'Guide',
            'Navigate up',
            'Navigate down',
            'Navigate left',
            'Navigate right',
            'Select',
            'Back',
            'Quick look',
            'Search',
          ]) {
            expect(
              find.semantics.byLabel(label),
              findsOneWidget,
              reason: 'Expected semantic control "$label" on Remote',
            );
          }
          await tester.scrollUntilVisible(
            find.text('Keyboard…'),
            160,
            scrollable: find.byType(Scrollable).last,
          );
          expect(find.semantics.byLabel('View'), findsOneWidget);
          expect(find.semantics.byLabel('Menu'), findsOneWidget);
          expect(find.semantics.byLabel('Keyboard'), findsOneWidget);
          expect(find.semantics.byLabel('Keyboard…'), findsNothing);

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          // Devices tab: Scan QR, Pair with link, Forget, Control, Wake, Sync
          // all use plain words without trailing ellipses.
          await tester.tap(find.text('Devices'));
          await tester.pumpAndSettle();

          expect(find.semantics.byLabel('Scan QR code'), findsOneWidget);
          expect(find.semantics.byLabel('Pair with link'), findsOneWidget);
          expect(
            find.semantics.byLabel('Forget Living room TV'),
            findsOneWidget,
          );
          expect(find.semantics.byLabel('Sync Living room TV'), findsOneWidget);
          expect(find.semantics.byLabel('Scan QR code…'), findsNothing);
          expect(find.semantics.byLabel('Pair with link…'), findsNothing);

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          // Appearance sheet: accent swatches & theme cards meet 48x48 and
          // labelled tap target guidelines.
          await tester.tap(find.byTooltip('Appearance…'));
          await tester.pumpAndSettle();

          expect(find.semantics.byLabel('Nexus theme'), findsOneWidget);
          expect(find.semantics.byLabel('Cyan accent colour'), findsOneWidget);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();

          // About screen: meets tap target & label guidelines and removes
          // ellipsis from semantic labels.
          final aboutTile = find.text('About Caskade Companion');
          await tester.scrollUntilVisible(
            aboutTile,
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.tap(aboutTile);
          await tester.pumpAndSettle();

          expect(find.byType(AboutScreen), findsOneWidget);
          expect(
            find.semantics.byLabel('Read full privacy policy'),
            findsOneWidget,
          );
          expect(find.semantics.byLabel('View MIT licence'), findsOneWidget);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'live-region semantics are attached to LaunchWaitBanner, live status badges, and Remote status feedback',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: CaskadeTheme.nexus(),
              localizationsDelegates: caskadeLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Column(
                  children: [
                    LaunchWaitBanner(
                      pendingLaunch: PendingLaunch(
                        gameId: 'hades-ii',
                        gameTitle: 'Hades II',
                        instanceId: 'demo-living-room',
                        instanceName: 'Living room TV',
                        startedAt: DateTime.utc(2026, 11, 28),
                        awaitingHostConfirmation: true,
                      ),
                    ),
                    const LinkStatusBadge(link: LinkQuality.reconnecting),
                    const StartingStatusBadge(),
                    const StoppingStatusBadge(),
                    const WakingStatusBadge(elapsed: Duration(seconds: 4)),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();

          final waitNode = tester.getSemantics(find.byType(LaunchWaitBanner));
          expect(waitNode.flagsCollection.isLiveRegion, isTrue);

          final reconnectingNode = tester.getSemantics(
            find.byType(LinkStatusBadge),
          );
          expect(reconnectingNode.flagsCollection.isLiveRegion, isTrue);
          expect(reconnectingNode.label, 'Reconnecting');

          final startingNode = tester.getSemantics(
            find.byType(StartingStatusBadge),
          );
          expect(startingNode.flagsCollection.isLiveRegion, isTrue);
          expect(startingNode.label, 'Starting');

          final stoppingNode = tester.getSemantics(
            find.byType(StoppingStatusBadge),
          );
          expect(stoppingNode.flagsCollection.isLiveRegion, isTrue);
          expect(stoppingNode.label, 'Stopping');

          final wakingNode = tester.getSemantics(
            find.byType(WakingStatusBadge),
          );
          expect(wakingNode.flagsCollection.isLiveRegion, isTrue);
          expect(wakingNode.label, 'Waking 4s');
        } finally {
          handle.dispose();
        }
      },
    );
  });

  group('1.5x and 2.0x dynamic type + boldText audit across en & sv', () {
    const viewports = <(String, Size)>[
      ('compact phone 360x640', Size(360, 640)),
      ('phone 390x844', Size(390, 844)),
      ('landscape phone 640x360', Size(640, 360)),
      ('landscape phone 844x390', Size(844, 390)),
      ('tablet 1024x768', Size(1024, 768)),
    ];

    for (final locale in const <Locale>[Locale('en'), Locale('sv')]) {
      for (final scale in const <double>[1.5, 2.0]) {
        for (final entry in viewports) {
          testWidgets(
            'all primary tabs and AppearanceSheet render with zero overflow at ${scale}x + boldText (${locale.languageCode}, ${entry.$1})',
            (tester) async {
              await _pumpAppWithAccessibility(
                tester,
                size: entry.$2,
                textScale: scale,
                boldText: true,
                locale: locale,
              );
              addTearDown(() {
                tester.view.resetPhysicalSize();
                tester.view.resetDevicePixelRatio();
              });

              expect(tester.takeException(), isNull);

              final isSwedish = locale.languageCode == 'sv';
              final navTabs = isSwedish
                  ? const <String>['Bibliotek', 'Fjärrkontroll', 'Enheter']
                  : const <String>['Library', 'Remote', 'Devices'];
              final navFinder = entry.$2.width >= 720
                  ? find.byType(NavigationRail)
                  : find.byType(NavigationBar);

              for (final tab in navTabs) {
                await tester.tap(
                  find.descendant(of: navFinder, matching: find.text(tab)),
                );
                await tester.pumpAndSettle();
                expect(
                  tester.takeException(),
                  isNull,
                  reason:
                      'Overflow on $tab at ${scale}x (${locale.languageCode}, ${entry.$1})',
                );
              }

              // Open Game Detail from Library at high scale and scroll through
              // every section (Hero, Releases, About, Playtime, Saves/Achievements).
              final libraryTab = isSwedish ? 'Bibliotek' : 'Library';
              await tester.tap(
                find.descendant(of: navFinder, matching: find.text(libraryTab)),
              );
              await tester.pumpAndSettle();
              await tester.tap(find.text('Hades II').first);
              await tester.pumpAndSettle();
              final savesHeading = isSwedish
                  ? 'SPARFILER & PRESTATIONER'
                  : 'SAVES & ACHIEVEMENTS';
              await tester.scrollUntilVisible(
                find.text(savesHeading),
                200,
                scrollable: find.byType(Scrollable).last,
              );
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'Overflow on GameDetail at ${scale}x (${locale.languageCode}, ${entry.$1})',
              );
              if (find.byType(GameDetailScreen).evaluate().isNotEmpty) {
                await tester.tap(find.byType(BackButton));
                await tester.pumpAndSettle();
              }

              // Open Appearance sheet.
              final appearanceTooltip = isSwedish ? 'Utseende…' : 'Appearance…';
              await tester.tap(find.byTooltip(appearanceTooltip));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'Overflow on AppearanceSheet at ${scale}x (${locale.languageCode}, ${entry.$1})',
              );
            },
          );
        }
      }
    }

    for (final locale in const <Locale>[Locale('en'), Locale('sv')]) {
      for (final entry in const <(String, Size)>[
        ('compact phone 360x640', Size(360, 640)),
        ('landscape phone 640x360', Size(640, 360)),
      ]) {
        testWidgets(
          'all dialogs, sheets, and AboutScreen render with zero overflow at 2.0x + boldText (${locale.languageCode}, ${entry.$1})',
          (tester) async {
            _setViewport(tester, entry.$2);
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            final controller = CompanionController(
              transport: DemoCompanionTransport(),
            );
            await controller.initialize();
            addTearDown(controller.dispose);

            Future<void> pumpSheet(Widget child) async {
              await tester.pumpWidget(
                MediaQuery(
                  data: MediaQueryData(
                    size: entry.$2,
                    textScaler: const TextScaler.linear(2.0),
                    boldText: true,
                  ),
                  child: MaterialApp(
                    locale: locale,
                    localizationsDelegates: caskadeLocalizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    theme: CaskadeTheme.nexus(),
                    home: Scaffold(body: child),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }

            // 1. CodePairingSheet
            await pumpSheet(
              CodePairingSheet(
                session: CodePairingSession(
                  deviceId: 'deck-1',
                  deviceName: 'Handheld Deck',
                  kind: DeviceKind.handheld,
                  os: DeviceOs.linux,
                  code: '482917',
                  expiresAt: DateTime.utc(2026, 11, 29),
                ),
                onConfirm: () async {},
                onCancel: () async {},
              ),
            );

            // 2. PairingLinkDialog
            await pumpSheet(PairingLinkDialog(onSubmit: (_) async => null));

            // 3. PairingLinkConfirmDialog (valid & invalid)
            await pumpSheet(
              PairingLinkConfirmDialog(
                preview: const PairingLinkPreview.valid(
                  endpointId: 'abc123def456ghi789',
                  deviceName: 'Living room TV',
                ),
                onConfirm: () async => null,
              ),
            );
            await pumpSheet(
              PairingLinkConfirmDialog(
                preview: const PairingLinkPreview.invalid(
                  PairingLinkInspector.invalidLinkMessage,
                ),
                onConfirm: () async => null,
              ),
            );

            // 4. QrScannerSheet (granted viewfinder & permanentlyDenied)
            final grantedBridge = _FakeQrBridge(CameraPermissionState.granted);
            addTearDown(grantedBridge.dispose);
            await pumpSheet(QrScannerSheet(bridge: grantedBridge));

            final deniedBridge = _FakeQrBridge(
              CameraPermissionState.permanentlyDenied,
            );
            addTearDown(deniedBridge.dispose);
            await pumpSheet(QrScannerSheet(bridge: deniedBridge));

            // 5. KeyboardEntrySheet
            await pumpSheet(
              KeyboardEntrySheet(
                controller: controller,
                fromSearchAction: true,
              ),
            );

            // 6. IdentityRecoveryDialog (also verified on light Engage theme)
            await pumpSheet(
              const IdentityRecoveryDialog(
                isMissing: false,
                reason: 'Keychain entry could not be decoded.',
              ),
            );

            // 7. AboutScreen
            await pumpSheet(
              AboutScreen(loader: () async => _sampleNoticesBundle()),
            );

            // 8. confirmStopGameDialog
            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData(
                  size: entry.$2,
                  textScaler: const TextScaler.linear(2.0),
                  boldText: true,
                ),
                child: MaterialApp(
                  locale: locale,
                  localizationsDelegates: caskadeLocalizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  theme: CaskadeTheme.nexus(),
                  home: Scaffold(
                    body: Builder(
                      builder: (context) => FilledButton(
                        onPressed: () {
                          unawaited(
                            confirmStopGameDialog(
                              context,
                              gameTitle: 'Hades II',
                              instanceName: 'Living room TV',
                            ),
                          );
                        },
                        child: const Text('Trigger'),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('Trigger'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('OS disableAnimations (Reduced Motion) support', () {
    testWidgets(
      'MediaQueryData(disableAnimations: true) disables decorative backdrop/HUD effects and zeroes animations without mutating AppearanceController.reduceEffects',
      (tester) async {
        final appearance = AppearanceController();
        addTearDown(appearance.dispose);
        expect(appearance.reduceEffects, isFalse);

        await _pumpAppWithAccessibility(
          tester,
          size: const Size(390, 844),
          disableAnimations: true,
          appearanceController: appearance,
        );
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // AppearanceController.reduceEffects remains false (OS flag is respected
        // independently without mutating user settings).
        expect(appearance.reduceEffects, isFalse);

        // Nexus backdrop grid/glow and HudPanel corners must NOT paint.
        expect(find.byKey(NexusBackdrop.effectsKey), findsNothing);
        expect(find.byKey(HudPanel.cornersKey), findsNothing);

        // MaterialApp theme animation duration is zeroed.
        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.themeAnimationDuration, Duration.zero);

        // Remote D-pad AnimatedContainer uses Duration.zero.
        await tester.tap(find.text('Remote'));
        await tester.pumpAndSettle();
        final dpadContainers = tester.widgetList<AnimatedContainer>(
          find.byType(AnimatedContainer),
        );
        expect(dpadContainers, isNotEmpty);
        for (final container in dpadContainers) {
          expect(container.duration, Duration.zero);
        }

        // KeyboardEntrySheet AnimatedPadding uses Duration.zero.
        await tester.scrollUntilVisible(
          find.text('Keyboard…'),
          160,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Keyboard…'));
        await tester.pumpAndSettle();
        final animatedPadding = tester.widget<AnimatedPadding>(
          find.byType(AnimatedPadding),
        );
        expect(animatedPadding.duration, Duration.zero);
      },
    );

    testWidgets(
      'GameCoverArt skips AnimatedOpacity fade when disableAnimations is true',
      (tester) async {
        final cache = ThumbnailDiskCache();
        final demo = DemoCompanionTransport();
        final snapshot = await demo.loadInitial();
        final game = snapshot.games.first;
        await cache.put(game.id, ThumbnailKind.cover, _samplePng);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: CaskadeTheme.nexus(),
              home: Scaffold(
                body: GameCoverArt(game: game, cache: cache),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(AnimatedOpacity), findsNothing);
      },
    );
  });

  group('OS highContrast palette & WCAG contrast audit', () {
    test(
      'all 4 high-contrast presets and every custom swatch meet strict WCAG contrast with opaque surfaces and borders',
      () {
        for (final preset in CaskadeThemePreset.values) {
          final hc = CaskadePalette.forPreset(preset, highContrast: true);
          expect(hc.isHighContrast, isTrue);
          expect(hc.brightness, preset.brightness);
          expect(hc.effectiveShowHudGrid, isFalse);
          expect(hc.effectiveShowHudCorners, isFalse);
          expect(hc.effectiveGlowStrength, 0.0);

          // 100% opaque surfaces and borders (no translucent washes).
          for (final opaqueColor in <Color>[
            hc.surfaceBase,
            hc.surfaceRaised,
            hc.surfaceRaisedSolid,
            hc.surfaceOverlay,
            hc.surfaceHover,
            hc.border,
            hc.borderStrong,
          ]) {
            expect(
              opaqueColor.a,
              closeTo(1.0, 0.001),
              reason:
                  '${preset.label} high-contrast surface/border must be opaque',
            );
          }

          final surfaces = <Color>[
            hc.surfaceBase,
            hc.surfaceRaisedSolid,
            hc.surfaceOverlay,
          ];
          for (final surface in surfaces) {
            expect(
              contrastRatio(hc.fg, surface),
              greaterThanOrEqualTo(7.0),
              reason: '${preset.label} HC fg must be >= 7:1',
            );
            expect(
              contrastRatio(hc.fgMuted, surface),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.label} HC fgMuted must be >= 4.5:1',
            );
            expect(
              contrastRatio(hc.fgSubtle, surface),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.label} HC fgSubtle must be >= 4.5:1',
            );
            expect(
              contrastRatio(hc.accent, surface),
              greaterThanOrEqualTo(kCaskadeHighContrastMinAccentContrast),
              reason: '${preset.label} HC accent must be >= 4.5:1',
            );
            expect(
              contrastRatio(hc.accentAlt, surface),
              greaterThanOrEqualTo(4.5),
              reason: '${preset.label} HC accentAlt must be >= 4.5:1',
            );
            for (final statusColor in <Color>[
              hc.statusInstalled,
              hc.statusAvailable,
              hc.statusEmulated,
              hc.statusMissing,
              hc.warning,
              hc.danger,
            ]) {
              expect(
                contrastRatio(statusColor, surface),
                greaterThanOrEqualTo(4.5),
                reason: '${preset.label} HC status colours must be >= 4.5:1',
              );
            }
          }
          expect(
            contrastRatio(hc.accentFg, hc.accent),
            greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
            reason: '${preset.label} HC accentFg on accent must be >= 4.5:1',
          );

          // Every curated custom swatch resolves to >= 4.5:1 in high contrast.
          for (final swatch in CaskadeTokens.accentSwatches) {
            final resolved = CaskadePalette.resolve(
              preset: preset,
              customAccent: swatch.color,
              highContrast: true,
            );
            for (final surface in surfaces) {
              expect(
                contrastRatio(resolved.accent, surface),
                greaterThanOrEqualTo(kCaskadeHighContrastMinAccentContrast),
                reason:
                    '${swatch.label} on ${preset.label} HC must meet >= 4.5:1',
              );
            }
            expect(
              contrastRatio(resolved.accentFg, resolved.accent),
              greaterThanOrEqualTo(kCaskadeMinAccentFgContrast),
            );
          }
        }
      },
    );

    testWidgets(
      'MediaQueryData(highContrast: true) activates high-contrast palette in CaskadeApp across all 4 presets with zero decorative effects',
      (tester) async {
        final appearance = AppearanceController();
        addTearDown(appearance.dispose);

        await _pumpAppWithAccessibility(
          tester,
          size: const Size(390, 844),
          highContrast: true,
          appearanceController: appearance,
        );
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final preset in CaskadeThemePreset.values) {
          appearance.setPreset(preset);
          await tester.pumpAndSettle();

          final ctx = tester.element(find.text('NOW PLAYING'));
          final active = CaskadePalette.of(ctx);
          final expected = CaskadePalette.forPreset(preset, highContrast: true);
          expect(active.isHighContrast, isTrue);
          expect(active.preset, preset);
          expect(active.surfaceBase, expected.surfaceBase);
          expect(active.surfaceRaised, expected.surfaceRaised);
          expect(active.borderStrong, expected.borderStrong);
          expect(active.fg, expected.fg);
          expect(find.byKey(NexusBackdrop.effectsKey), findsNothing);
          expect(find.byKey(HudPanel.cornersKey), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'IdentityRecoveryDialog uses active CaskadePalette on light Engage and high-contrast themes',
      (tester) async {
        for (final highContrast in const <bool>[false, true]) {
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: const Size(390, 844),
                highContrast: highContrast,
              ),
              child: MaterialApp(
                theme: CaskadeTheme.build(
                  preset: CaskadeThemePreset.engage,
                  highContrast: highContrast,
                ),
                home: const Scaffold(
                  body: IdentityRecoveryDialog(
                    isMissing: true,
                    reason: 'Missing entry',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final expected = CaskadePalette.forPreset(
            CaskadeThemePreset.engage,
            highContrast: highContrast,
          );
          final bodyText = tester.widget<Text>(
            find.textContaining('Your device identity could not be read.'),
          );
          expect(bodyText.style?.color, expected.fg);
          expect(
            contrastRatio(bodyText.style!.color!, expected.surfaceOverlay),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );
  });

  group('OS boldText support', () {
    testWidgets(
      'MediaQueryData(boldText: true) renders cleanly across all tabs without overflow',
      (tester) async {
        await _pumpAppWithAccessibility(
          tester,
          size: const Size(360, 640),
          boldText: true,
        );
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        expect(tester.takeException(), isNull);
        for (final tab in const <String>['Library', 'Remote', 'Devices']) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
