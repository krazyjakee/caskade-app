import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/game_detail.dart';
import 'package:caskade_app/screens/game_detail_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingDetailTransport extends DemoCompanionTransport {
  String? lastLaunchedGameId;
  String? lastLaunchedReleaseId;
  int launchCount = 0;
  int stopCount = 0;
  int detailRequestCount = 0;
  bool failGetGameDetails = false;

  @override
  Future<GameDetails> getGameDetails(String instanceId, String gameId) async {
    detailRequestCount += 1;
    if (failGetGameDetails) {
      throw UnsupportedError('Host does not support GetGameDetails yet.');
    }
    return super.getGameDetails(instanceId, gameId);
  }

  @override
  Future<PairedInstance> launchGame(
    String instanceId,
    String gameId, {
    String? releaseId,
  }) {
    launchCount += 1;
    lastLaunchedGameId = gameId;
    lastLaunchedReleaseId = releaseId;
    return super.launchGame(instanceId, gameId, releaseId: releaseId);
  }

  @override
  Future<PairedInstance> stopGame(String instanceId) {
    stopCount += 1;
    return super.stopGame(instanceId);
  }
}

void main() {
  group('GameDetails models', () {
    test(
      'fallbackFromSummary derives release, playtime source, and tags cleanly',
      () {
        const summary = GameSummary(
          id: 'test-game',
          title: 'Test Game',
          platform: 'PC',
          source: 'Steam',
          status: GameStatus.installed,
          playtime: Duration(hours: 6, minutes: 30),
          favourite: false,
          accentSeed: 2,
          genres: <String>['Action', 'Sci-fi'],
          summary: 'A concise test description.',
        );

        final fallback = GameDetails.fallbackFromSummary(summary);
        expect(fallback.gameId, 'test-game');
        expect(fallback.isFallback, isTrue);
        expect(fallback.releases, hasLength(1));
        expect(fallback.preferredRelease?.id, 'test-game:default');
        expect(fallback.preferredRelease?.canPlay, isTrue);
        expect(fallback.playtimeSources, hasLength(1));
        expect(fallback.playtimeSources.first.source, 'Steam');
        expect(fallback.totalPlaytime, const Duration(hours: 6, minutes: 30));
        expect(fallback.tags, <String>['Action', 'Sci-fi']);
        expect(fallback.achievements, isNull);
        expect(fallback.saves, isNull);
      },
    );

    test('formats install sizes and achievement percentages accurately', () {
      expect(formatInstallSize(4194304), '4.0 MB');
      expect(formatInstallSize(15891378995), '15 GB');
      expect(formatInstallSize(1288490188), '1.2 GB');

      const summary = AchievementSummary(unlocked: 28, total: 45);
      expect(summary.percentage, 62);
      const empty = AchievementSummary(unlocked: 0, total: 0);
      expect(empty.progress, 0.0);
      expect(empty.percentage, 0);
    });
  });

  group('GameDetailScreen navigation & sections', () {
    testWidgets(
      'tapping a game in LibraryScreen opens GameDetailScreen with releases, playtime, tags, age rating, recent sessions, saves, and achievements',
      (tester) async {
        final transport = _RecordingDetailTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final hadesCard = find.ancestor(
          of: find.text('Hades II'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(of: hadesCard, matching: find.text('Hades II')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GameDetailScreen), findsOneWidget);
        expect(find.byType(GameDetailView), findsOneWidget);
        expect(transport.detailRequestCount, 1);

        // Top hero metadata & age rating.
        expect(find.text('PEGI 12'), findsOneWidget);
        expect(find.text('Stop…'), findsOneWidget);

        // Single-release install section.
        final scrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('INSTALL & LAUNCH'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('Steam (PC)'), findsOneWidget);

        // About & tags.
        await tester.scrollUntilVisible(
          find.text('Controller friendly'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('Mythology'), findsOneWidget);

        // Playtime breakdown & recent sessions.
        await tester.scrollUntilVisible(
          find.text('Recent sessions'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('PLAYTIME'), findsOneWidget);
        expect(find.text('Steam'), findsWidgets);
        expect(find.text('Local'), findsOneWidget);
        expect(find.textContaining('Living room TV'), findsWidgets);

        // Read-only saves & cached achievements.
        await tester.scrollUntilVisible(
          find.text('Boon of the Moon'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('SAVES & ACHIEVEMENTS'), findsOneWidget);
        expect(find.text('Read-only'), findsOneWidget);
        expect(find.text('3 save slots'), findsOneWidget);
        expect(find.textContaining('Local + Caskade sync'), findsOneWidget);
        expect(find.text('28 / 45 unlocked (62%)'), findsOneWidget);
        expect(find.text('Boon of the Moon'), findsOneWidget);
      },
    );

    testWidgets(
      'picking a specific release (Steam vs Emulated) passes that releaseId to launchGame',
      (tester) async {
        final transport = _RecordingDetailTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        // Filter to Emulated so Chrono Trigger is immediately visible.
        await tester.tap(find.widgetWithText(ChoiceChip, 'Emulated'));
        await tester.pumpAndSettle();

        final chronoCard = find.ancestor(
          of: find.text('Chrono Trigger'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(
            of: chronoCard,
            matching: find.text('Chrono Trigger'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GameDetailScreen), findsOneWidget);
        expect(find.text('RELEASES'), findsOneWidget);
        expect(find.text('2 entries'), findsOneWidget);
        expect(
          find.text('Launch target: Super Nintendo (Mesen)'),
          findsOneWidget,
        );

        // Pick the Steam PC Edition release instead of the default Emulated one.
        final steamOption = find.byKey(
          const ValueKey<String>('release-option-chrono-trigger:steam'),
        );
        final detailScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          steamOption,
          200,
          scrollable: detailScrollable,
        );
        await tester.ensureVisible(steamOption);
        await tester.pumpAndSettle();
        await tester.tap(steamOption);
        await tester.pumpAndSettle();

        // Scroll back to the top hero bar and tap Play.
        final playButton = find.text('Play on Living room TV');
        await tester.scrollUntilVisible(
          playButton,
          -200,
          scrollable: detailScrollable,
        );
        await tester.ensureVisible(playButton);
        await tester.pumpAndSettle();
        expect(find.text('Launch target: PC Edition (Steam)'), findsOneWidget);

        await tester.tap(playButton);
        await tester.pumpAndSettle();

        expect(transport.launchCount, 1);
        expect(transport.lastLaunchedGameId, 'chrono-trigger');
        expect(transport.lastLaunchedReleaseId, 'chrono-trigger:steam');
        expect(find.text('Stop…'), findsOneWidget);
      },
    );

    testWidgets(
      'one-press Play, Stop… confirmation, and Favourite toggle at top of GameDetailScreen update state cleanly',
      (tester) async {
        final transport = _RecordingDetailTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        // Celeste starts as favourite=true and not running.
        final celesteCard = find.ancestor(
          of: find.text('Celeste'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(of: celesteCard, matching: find.text('Celeste')),
        );
        await tester.pumpAndSettle();

        // Toggle favourite off then back on at the top of the screen.
        expect(find.byTooltip('Remove from favourites'), findsOneWidget);
        await tester.tap(find.byTooltip('Remove from favourites'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Add to favourites'), findsOneWidget);

        await tester.tap(find.byTooltip('Add to favourites'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Remove from favourites'), findsOneWidget);

        // One-press Play launches the preferred release (celeste:gog).
        await tester.tap(find.text('Play on Living room TV'));
        await tester.pumpAndSettle();
        expect(transport.lastLaunchedGameId, 'celeste');
        expect(transport.lastLaunchedReleaseId, 'celeste:gog');
        expect(find.text('Running now'), findsOneWidget);
        expect(find.text('Stop…'), findsOneWidget);

        // Stop… prompts confirmation; Keep playing aborts, Stop ends session.
        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();
        expect(find.text('Stop Celeste?'), findsOneWidget);
        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();
        expect(transport.stopCount, 0);
        expect(find.text('Stop…'), findsOneWidget);

        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop'));
        await tester.pumpAndSettle();
        expect(transport.stopCount, 1);
        expect(find.text('Play on Living room TV'), findsOneWidget);
      },
    );

    testWidgets(
      'offline / unsupported host renders graceful fallback details from GameSummary',
      (tester) async {
        final transport = _RecordingDetailTransport()
          ..failGetGameDetails = true;
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: GameDetailScreen(
              controller: controller,
              gameId: 'hades-ii',
              initialGame: controller.gameById('hades-ii'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Hades II'), findsWidgets);
        expect(find.text('Showing cached summary details.'), findsOneWidget);
        expect(find.text('INSTALL & LAUNCH'), findsOneWidget);
        expect(find.text('Steam (PC)'), findsOneWidget);

        final scrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('SAVES & ACHIEVEMENTS'),
          200,
          scrollable: scrollable,
        );
        expect(
          find.text('Connect to your Caskade PC to view save sync status.'),
          findsOneWidget,
        );
        expect(
          find.text('Connect to your Caskade PC to view cached achievements.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'offline paired instance falls back to cached GameSummary and disables Play cleanly',
      (tester) async {
        final transport = _RecordingDetailTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        // Switch to the offline Den PC fixture (keep cached summary in initialGame).
        final hades = controller.gameById('hades-ii')!;
        await controller.selectInstance('demo-den-pc');

        await tester.pumpWidget(
          MaterialApp(
            home: GameDetailScreen(
              controller: controller,
              gameId: hades.id,
              initialGame: hades,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Den PC is offline. Showing cached summary details.'),
          findsOneWidget,
        );
        final playButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Play on Den PC'),
        );
        expect(playButton.onPressed, isNull);
      },
    );
  });
}
