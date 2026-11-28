import 'package:caskade_app/app.dart';
import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/power_action_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _CustomCapabilitiesTransport extends DemoCompanionTransport {
  _CustomCapabilitiesTransport({
    required this.initialCaps,
    this.initialLink = LinkQuality.lan,
    this.initialWakeMacs = const <String>[],
    this.initialAutoDiscovered = false,
  });

  final HostPowerCapabilities initialCaps;
  final LinkQuality initialLink;
  final List<String> initialWakeMacs;
  final bool initialAutoDiscovered;

  @override
  Future<CompanionSnapshot> loadInitial() async {
    final base = await super.loadInitial();
    final updated = <PairedInstance>[
      for (final item in base.pairedInstances)
        if (item.id == 'demo-living-room-tv')
          item.copyWith(
            link: initialLink,
            powerCapabilities: initialCaps,
            canWake: initialWakeMacs.isNotEmpty,
            wakeMacs: initialWakeMacs,
            wakeMacsAutoDiscovered: initialAutoDiscovered,
            discoveredWolMacs: initialAutoDiscovered
                ? initialWakeMacs
                : const <String>[],
          )
        else
          item,
    ];
    return CompanionSnapshot(
      pairedInstances: updated,
      nearbyInstances: base.nearbyInstances,
      games: base.games,
      activeInstanceId: base.activeInstanceId,
    );
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
}

void main() {
  group('HostPowerCapabilities and WakeMacParser', () {
    test('supports() and any/isEmpty reflect each capability accurately', () {
      expect(HostPowerCapabilities.none.any, isFalse);
      expect(HostPowerCapabilities.none.isEmpty, isTrue);
      expect(
        HostPowerCapabilities.none.supports(HostPowerAction.sleep),
        isFalse,
      );

      const sleepOnly = HostPowerCapabilities(sleep: true);
      expect(sleepOnly.any, isTrue);
      expect(sleepOnly.isEmpty, isFalse);
      expect(sleepOnly.supports(HostPowerAction.sleep), isTrue);
      expect(sleepOnly.supports(HostPowerAction.reboot), isFalse);
      expect(sleepOnly.supports(HostPowerAction.shutdown), isFalse);

      const full = HostPowerCapabilities(
        sleep: true,
        reboot: true,
        shutdown: true,
      );
      expect(full.supports(HostPowerAction.sleep), isTrue);
      expect(full.supports(HostPowerAction.reboot), isTrue);
      expect(full.supports(HostPowerAction.shutdown), isTrue);
    });

    test('WakeMacParser validates unicast MACs and preserves host order', () {
      expect(WakeMacParser.parse('A4-BB-6D-12-34-56'), 'a4:bb:6d:12:34:56');
      expect(WakeMacParser.parse('  d8:bb:c1:42:10:aa  '), 'd8:bb:c1:42:10:aa');
      expect(WakeMacParser.parse('00:00:00:00:00:00'), isNull);
      expect(WakeMacParser.parse('ff:ff:ff:ff:ff:ff'), isNull);
      expect(WakeMacParser.parse('01:00:5e:00:00:01'), isNull);
      expect(WakeMacParser.parse('a4:bb-6d:12:34:56'), isNull);
      expect(WakeMacParser.parse('not-a-mac'), isNull);

      expect(
        WakeMacParser.normaliseList(const <String>[
          '00:00:00:00:00:00',
          'D8-BB-C1-42-10-AA',
          '7c:5a:1c:90:22:04',
          'd8:bb:c1:42:10:aa',
          'ff:ff:ff:ff:ff:ff',
        ]),
        equals(const <String>['d8:bb:c1:42:10:aa', '7c:5a:1c:90:22:04']),
      );
    });
  });

  group('Power button gating on Home and Devices screens', () {
    testWidgets(
      'hides Power… button when powerCapabilities is empty and shows it when any capability is advertised online',
      (tester) async {
        final noCapsTransport = _CustomCapabilitiesTransport(
          initialCaps: HostPowerCapabilities.none,
        );
        addTearDown(noCapsTransport.dispose);

        await tester.pumpWidget(CaskadeApp(transport: noCapsTransport));
        await tester.pumpAndSettle();

        // Home: Power… hidden when capabilities are empty.
        expect(find.text('Power…'), findsNothing);

        // Devices: Power… hidden for both online (no caps) and offline hosts.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        expect(find.text('Power…'), findsNothing);

        // Push live capabilities update -> Power… appears immediately on Devices & Home!
        noCapsTransport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            consoleMode: true,
            powerCapabilities: HostPowerCapabilities(sleep: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Power…'), findsOneWidget);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(find.text('Power…'), findsOneWidget);
      },
    );

    testWidgets('hides Power… button when host is offline', (tester) async {
      final offlineTransport = _CustomCapabilitiesTransport(
        initialCaps: const HostPowerCapabilities(
          sleep: true,
          reboot: true,
          shutdown: true,
        ),
        initialLink: LinkQuality.offline,
        initialWakeMacs: const <String>['a4:bb:6d:12:34:56'],
        initialAutoDiscovered: true,
      );
      addTearDown(offlineTransport.dispose);

      await tester.pumpWidget(CaskadeApp(transport: offlineTransport));
      await tester.pumpAndSettle();

      expect(find.text('Power…'), findsNothing);
      expect(find.text('Wake'), findsOneWidget);
    });
  });

  group('Power action dispatch, confirmation dialogs, and host refusals', () {
    testWidgets(
      'Sleep dispatches immediately from Home and transitions host offline',
      (tester) async {
        final transport = DemoCompanionTransport();
        addTearDown(transport.dispose);

        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        expect(find.text('Power…'), findsOneWidget);
        await tester.tap(find.text('Power…'));
        await tester.pumpAndSettle();

        // Sheet displays running game warning and all three supported actions.
        expect(find.text('Power options'), findsOneWidget);
        expect(
          find.text('Hades II is running. Unsaved progress may be lost.'),
          findsOneWidget,
        );
        expect(find.text('Sleep'), findsOneWidget);
        expect(find.text('Restart…'), findsOneWidget);
        expect(find.text('Shut down…'), findsOneWidget);

        // Tapping Sleep dispatches immediately with no secondary dialog.
        await tester.tap(find.text('Sleep'));
        await tester.pumpAndSettle();

        expect(transport.sentPowerActions, [
          ('demo-living-room-tv', HostPowerAction.sleep),
        ]);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Power…'), findsNothing);
      },
    );

    testWidgets(
      'Restart… and Shut down… require confirmation, warn about running game, and honour Cancel vs Confirm',
      (tester) async {
        final transport = DemoCompanionTransport();
        addTearDown(transport.dispose);

        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        // Open Power sheet from Devices tab.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Power…'));
        await tester.pumpAndSettle();

        // Tap Restart… -> confirmation dialog appears with running-game warning.
        await tester.tap(find.text('Restart…'));
        await tester.pumpAndSettle();

        expect(find.text('Restart Living room TV?'), findsOneWidget);
        expect(
          find.text('Hades II is running. Unsaved progress may be lost.'),
          findsNWidgets(2), // once in sheet behind, once in confirmation dialog
        );

        // Cancel aborts without dispatching.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(transport.sentPowerActions, isEmpty);

        // Tap Shut down… and confirm -> dispatches HostPowerAction.shutdown.
        await tester.tap(find.text('Shut down…'));
        await tester.pumpAndSettle();

        expect(find.text('Shut down Living room TV?'), findsOneWidget);
        await tester.tap(find.text('Shut down'));
        await tester.pumpAndSettle();

        expect(transport.sentPowerActions, [
          ('demo-living-room-tv', HostPowerAction.shutdown),
        ]);
      },
    );

    testWidgets('surfaces host CommandRefusedException verbatim in UI banner', (
      tester,
    ) async {
      final transport = DemoCompanionTransport();
      addTearDown(transport.dispose);
      const refusal =
          'Remote power actions are disabled in Caskade Settings on Living room TV.';
      transport.nextPowerRefusal = refusal;

      await tester.pumpWidget(CaskadeApp(transport: transport));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Power…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sleep'));
      await tester.pumpAndSettle();

      // Host refusal message is rendered verbatim, host stays online.
      expect(find.text(refusal), findsOneWidget);
      expect(find.text('LAN'), findsOneWidget);
      expect(transport.sentPowerActions, isEmpty);
    });
  });

  group('Automatic WoL MAC discovery and manual override', () {
    test(
      'learns MAC automatically from InstanceStatePush.wolMacs without overwriting user-edited MAC',
      () async {
        final transport = _CustomCapabilitiesTransport(
          initialCaps: const HostPowerCapabilities(sleep: true),
          initialWakeMacs: const <String>[],
          initialAutoDiscovered: false,
        );
        final controller = CompanionController(transport: transport);
        addTearDown(() async {
          controller.dispose();
          await transport.dispose();
        });
        await controller.initialize();

        expect(controller.activeInstance?.wakeMacs, isEmpty);
        expect(controller.activeInstance?.canWake, isFalse);

        // Live host state advertises wolMacs -> learns first valid MAC automatically.
        transport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            consoleMode: true,
            wolMacs: <String>[
              '00:00:00:00:00:00',
              'AA-BB-CC-DD-EE-11',
              '7c:5a:1c:90:22:04',
            ],
            powerCapabilities: HostPowerCapabilities(sleep: true),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.activeInstance?.wakeMacs,
          equals(const <String>['aa:bb:cc:dd:ee:11', '7c:5a:1c:90:22:04']),
        );
        expect(controller.activeInstance?.primaryWakeMac, 'aa:bb:cc:dd:ee:11');
        expect(controller.activeInstance?.wakeMacsAutoDiscovered, isTrue);
        expect(controller.activeInstance?.wakeMacsUserEdited, isFalse);
        expect(controller.activeInstance?.canWake, isTrue);

        // User saves a manual MAC override.
        final invalidError = await controller.updateWakeMacOverride(
          'demo-living-room-tv',
          'not-a-valid-mac',
        );
        expect(invalidError, isNotNull);

        final saveError = await controller.updateWakeMacOverride(
          'demo-living-room-tv',
          'DE:AD:BE:EF:00:01',
        );
        expect(saveError, isNull);
        expect(
          controller.activeInstance?.wakeMacs,
          equals(const <String>['de:ad:be:ef:00:01']),
        );
        expect(controller.activeInstance?.wakeMacsUserEdited, isTrue);
        expect(controller.activeInstance?.wakeMacsAutoDiscovered, isFalse);

        // Subsequent host wolMacs push MUST NOT overwrite the user-edited MAC!
        transport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            consoleMode: true,
            wolMacs: <String>['12:34:56:78:9a:bc'],
            powerCapabilities: HostPowerCapabilities(sleep: true),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.activeInstance?.wakeMacs,
          equals(const <String>['de:ad:be:ef:00:01']),
        );
        expect(controller.activeInstance?.wakeMacsUserEdited, isTrue);

        // Clearing manual override restores the latest discovered wolMacs.
        final clearError = await controller.updateWakeMacOverride(
          'demo-living-room-tv',
          '',
        );
        expect(clearError, isNull);
        expect(
          controller.activeInstance?.wakeMacs,
          equals(const <String>['12:34:56:78:9a:bc']),
        );
        expect(controller.activeInstance?.wakeMacsUserEdited, isFalse);
        expect(controller.activeInstance?.wakeMacsAutoDiscovered, isTrue);
      },
    );

    testWidgets(
      'DevicesScreen displays learned-automatically indicator and allows manual MAC override & reset',
      (tester) async {
        final transport = DemoCompanionTransport();
        addTearDown(transport.dispose);

        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        expect(
          find.text('Wake-on-LAN: a4:bb:6d:12:34:56 · Learned automatically'),
          findsOneWidget,
        );

        // Open Wake-on-LAN MAC dialog for Living room TV and save manual override.
        await tester.tap(
          find.byTooltip('Edit Wake-on-LAN MAC address for Living room TV'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Wake-on-LAN address'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'DE:AD:BE:EF:00:02');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(
          find.text('Wake-on-LAN: de:ad:be:ef:00:02 · Manual'),
          findsOneWidget,
        );

        // Re-open dialog and tap Use automatic to revert to discovered MAC.
        await tester.tap(
          find.byTooltip('Edit Wake-on-LAN MAC address for Living room TV'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use automatic'));
        await tester.pumpAndSettle();

        expect(
          find.text('Wake-on-LAN: a4:bb:6d:12:34:56 · Learned automatically'),
          findsOneWidget,
        );
      },
    );
  });

  group('Power controls accessibility & 2.0x dynamic type audit', () {
    testWidgets(
      'Power buttons and PowerActionSheet expose ellipsis-free semantics and meet tap target guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          _setViewport(tester, const Size(390, 844));
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final transport = DemoCompanionTransport();
          addTearDown(transport.dispose);

          await tester.pumpWidget(CaskadeApp(transport: transport));
          await tester.pumpAndSettle();

          expect(
            find.semantics.byLabel('Power options for Living room TV'),
            findsOneWidget,
          );
          expect(find.semantics.byLabel('Power…'), findsNothing);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

          await tester.tap(find.text('Power…'));
          await tester.pumpAndSettle();

          expect(
            find.semantics.byLabel('Put Living room TV to sleep'),
            findsOneWidget,
          );
          expect(
            find.semantics.byLabel('Restart Living room TV'),
            findsOneWidget,
          );
          expect(
            find.semantics.byLabel('Shut down Living room TV'),
            findsOneWidget,
          );
          expect(find.semantics.byLabel('Restart…'), findsNothing);
          expect(find.semantics.byLabel('Shut down…'), findsNothing);

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        } finally {
          handle.dispose();
        }
      },
    );

    for (final locale in const <Locale>[Locale('en'), Locale('sv')]) {
      for (final entry in const <(String, Size)>[
        ('compact phone 360x640', Size(360, 640)),
        ('landscape phone 640x360', Size(640, 360)),
      ]) {
        testWidgets(
          'PowerActionSheet and confirmPowerActionDialog render with zero overflow at 2.0x + boldText (${locale.languageCode}, ${entry.$1})',
          (tester) async {
            _setViewport(tester, entry.$2);
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            const sampleInstance = PairedInstance(
              id: 'tv-1',
              name: 'Living room TV',
              kind: DeviceKind.tv,
              os: DeviceOs.linux,
              link: LinkQuality.lan,
              activeAccount: 'Alex',
              consoleMode: true,
              canWake: true,
              wakeMacs: <String>['a4:bb:6d:12:34:56'],
              wakeMacsAutoDiscovered: true,
              powerCapabilities: HostPowerCapabilities(
                sleep: true,
                reboot: true,
                shutdown: true,
              ),
              runningGameId: 'hades-ii',
              runningGameTitle: 'Hades II',
            );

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
                    body: PowerActionSheet(
                      instance: sampleInstance,
                      onSelectAction: (_) async => true,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // Trigger confirmation dialog at 2.0x + boldText as well.
            final shutdownLabel = locale.languageCode == 'sv'
                ? 'Stäng av…'
                : 'Shut down…';
            await tester.scrollUntilVisible(
              find.text(shutdownLabel),
              150,
              scrollable: find.byType(Scrollable).last,
            );
            await tester.tap(find.text(shutdownLabel));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
