import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/library_cache.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/game_detail.dart';
import 'package:caskade_app/screens/game_detail_screen.dart';
import 'package:caskade_app/screens/library_screen.dart';
import 'package:caskade_app/state/appearance_controller.dart';
import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:caskade_app/widgets/responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Demo transport with an expanded 40-game library so scroll preservation
/// across orientation changes can be verified with non-trivial scroll extents.
class _LargeDemoTransport extends DemoCompanionTransport {
  _LargeDemoTransport({int count = 40})
    : _games = List<GameSummary>.generate(count, (index) {
        final number = (index + 1).toString().padLeft(2, '0');
        return GameSummary(
          id: 'tablet-game-$number',
          title: 'Starlight Quest $number',
          platform: index.isEven ? 'PC' : 'Super Nintendo',
          source: index.isEven ? 'Steam' : 'Mesen',
          status: index.isEven ? GameStatus.installed : GameStatus.emulated,
          playtime: Duration(hours: 2 + index),
          favourite: index % 5 == 0,
          accentSeed: index % 7,
          lastPlayed: DateTime.utc(
            2026,
            11,
            28,
          ).subtract(Duration(days: index)),
          releaseYear: 2010 + (index % 16),
          genres: const ['Action', 'Adventure'],
          summary: 'Synthetic game #$number for tablet split-layout tests.',
        );
      });

  final List<GameSummary> _games;

  @override
  Future<CompanionSnapshot> loadInitial() async {
    final base = await super.loadInitial();
    return CompanionSnapshot(
      pairedInstances: base.pairedInstances,
      nearbyInstances: base.nearbyInstances,
      games: _games,
      activeInstanceId: base.activeInstanceId,
    );
  }

  @override
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) async {
    final clampedOffset = GamesPage.clampOffset(offset);
    final clampedLimit = GamesPage.clampLimit(limit);
    if (clampedOffset >= _games.length) {
      return GamesPage(
        games: const [],
        total: _games.length,
        offset: clampedOffset,
        limit: clampedLimit,
      );
    }
    final end = (clampedOffset + clampedLimit).clamp(0, _games.length);
    return GamesPage(
      games: List<GameSummary>.unmodifiable(_games.sublist(clampedOffset, end)),
      total: _games.length,
      offset: clampedOffset,
      limit: clampedLimit,
    );
  }

  @override
  Future<GameDetails> getGameDetails(String instanceId, String gameId) async {
    final match = _games.where((g) => g.id == gameId).firstOrNull;
    if (match != null) {
      return GameDetails.fallbackFromSummary(match);
    }
    return super.getGameDetails(instanceId, gameId);
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
}

void main() {
  group('Adaptive NavigationBar vs NavigationRail shell', () {
    testWidgets(
      'phone viewport (390x844) renders bottom NavigationBar and no NavigationRail',
      (tester) async {
        _setViewport(tester, const Size(390, 844));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    for (final entry in <(String, Size, bool)>[
      ('iPad portrait (768x1024)', const Size(768, 1024), false),
      ('iPad Air portrait (834x1194)', const Size(834, 1194), false),
      ('iPad Pro 11" landscape (1194x834)', const Size(1194, 834), true),
      ('iPad Pro 12.9" landscape (1366x1024)', const Size(1366, 1024), true),
    ]) {
      testWidgets(
        '${entry.$1} renders NavigationRail (extended=${entry.$3}) and visits all 4 tabs without overflow',
        (tester) async {
          _setViewport(tester, entry.$2);
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            CaskadeApp(transport: DemoCompanionTransport()),
          );
          await tester.pumpAndSettle();

          expect(find.byType(NavigationBar), findsNothing);
          expect(find.byType(NavigationRail), findsOneWidget);
          final rail = tester.widget<NavigationRail>(
            find.byType(NavigationRail),
          );
          expect(rail.extended, entry.$3);
          if (!entry.$3) {
            expect(rail.labelType, NavigationRailLabelType.all);
          }

          for (final tab in const <String>[
            'Library',
            'Remote',
            'Devices',
            'Home',
          ]) {
            await tester.tap(
              find.descendant(
                of: find.byType(NavigationRail),
                matching: find.text(tab),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.$1} should render $tab tab cleanly',
            );
          }
        },
      );
    }

    testWidgets(
      'NavigationRail adapts cleanly across dark Nexus and light Engage themes',
      (tester) async {
        _setViewport(tester, const Size(1194, 834));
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

        for (final preset in CaskadeThemePreset.values) {
          appearance.setPreset(preset);
          await tester.pumpAndSettle();
          final railCtx = tester.element(find.byType(NavigationRail));
          final expected = CaskadePalette.forPreset(preset);
          expect(
            Theme.of(railCtx).navigationRailTheme.backgroundColor,
            expected.surfaceRaisedSolid,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('Library tablet split layout & inline Quick Look panel', () {
    testWidgets(
      'shows inline Quick Look side panel alongside Library list on iPad landscape without pushing a route',
      (tester) async {
        _setViewport(tester, const Size(1194, 834));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Library'),
          ),
        );
        await tester.pumpAndSettle();

        // Inline Quick Look side panel starts with its empty guidance prompt.
        final quickLookPanel = find.byKey(LibraryScreen.quickLookPanelKey);
        expect(quickLookPanel, findsOneWidget);
        expect(
          find.descendant(
            of: quickLookPanel,
            matching: find.text(
              'Select a game to inspect details, releases, and playtime.',
            ),
          ),
          findsOneWidget,
        );
        expect(find.byType(GameDetailView), findsNothing);
        expect(find.byType(GameDetailScreen), findsNothing);

        // Tapping Hades II populates the inline Quick Look panel without
        // pushing a full-screen route.
        final hadesCard = find.ancestor(
          of: find.text('Hades II'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(of: hadesCard, matching: find.text('Hades II')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GameDetailScreen), findsNothing);
        expect(
          find.descendant(
            of: quickLookPanel,
            matching: find.byType(GameDetailView),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: quickLookPanel, matching: find.text('PEGI 12')),
          findsOneWidget,
        );
        expect(tester.widget<GameListCard>(hadesCard).isSelected, isTrue);

        // Quick Look sits to the right of the Library list pane.
        final listRect = tester.getRect(hadesCard);
        final panelRect = tester.getRect(quickLookPanel);
        expect(listRect.right, lessThanOrEqualTo(panelRect.left + 2));

        // Selecting another game switches Quick Look inline.
        final emulatedChip = find.widgetWithText(ChoiceChip, 'Emulated');
        await tester.ensureVisible(emulatedChip);
        await tester.pumpAndSettle();
        await tester.tap(emulatedChip);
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

        expect(
          find.descendant(of: quickLookPanel, matching: find.text('RELEASES')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: quickLookPanel, matching: find.text('2 entries')),
          findsOneWidget,
        );

        // Expanding opens full GameDetailScreen and popping returns cleanly.
        await tester.tap(find.byTooltip('Open full page'));
        await tester.pumpAndSettle();
        expect(find.byType(GameDetailScreen), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(GameDetailScreen), findsNothing);
        expect(
          find.descendant(
            of: quickLookPanel,
            matching: find.byType(GameDetailView),
          ),
          findsOneWidget,
        );

        // Closing Quick Look restores the empty prompt.
        await tester.tap(find.byTooltip('Close quick look'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: quickLookPanel,
            matching: find.byType(GameDetailView),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: quickLookPanel,
            matching: find.text(
              'Select a game to inspect details, releases, and playtime.',
            ),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('Orientation change state, focus, and scroll preservation', () {
    testWidgets(
      'rotating across 600x900 <-> 900x600 keeps active tab, search text, and TextField focus intact',
      (tester) async {
        _setViewport(tester, const Size(600, 900));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);

        // Switch to Library and focus the search input with a query.
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final searchField = find.byType(TextField);
        await tester.tap(searchField);
        await tester.enterText(searchField, 'Chrono');
        await tester.pumpAndSettle();

        expect(find.text('Chrono Trigger'), findsOneWidget);
        final editableBefore = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(editableBefore.widget.focusNode.hasFocus, isTrue);

        // Rotate to landscape tablet (900x600 -> NavigationRail + split Library).
        _setViewport(tester, const Size(900, 600));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byKey(LibraryScreen.quickLookPanelKey), findsOneWidget);
        expect(find.text('Chrono Trigger'), findsOneWidget);

        final editableLandscape = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(editableLandscape.widget.controller.text, 'Chrono');
        expect(editableLandscape.widget.focusNode.hasFocus, isTrue);

        // Rotate back to portrait (600x900 -> NavigationBar + single pane).
        _setViewport(tester, const Size(600, 900));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.byKey(LibraryScreen.quickLookPanelKey), findsNothing);
        expect(find.text('Chrono Trigger'), findsOneWidget);

        final editablePortraitAgain = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(editablePortraitAgain.widget.controller.text, 'Chrono');
        expect(editablePortraitAgain.widget.focusNode.hasFocus, isTrue);
      },
    );

    testWidgets(
      'rotating across 834x1194 <-> 1194x834 preserves Library scroll offset and selected game',
      (tester) async {
        _setViewport(tester, const Size(834, 1194));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: _LargeDemoTransport(count: 40)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Library'),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll down the Library list in portrait tablet mode.
        final libraryList = find.byKey(CaskadeScrollKeys.libraryList);
        expect(libraryList, findsOneWidget);
        final scrollableBefore = tester.state<ScrollableState>(
          find.descendant(of: libraryList, matching: find.byType(Scrollable)),
        );
        scrollableBefore.position.jumpTo(420.0);
        await tester.pumpAndSettle();
        expect(scrollableBefore.position.pixels, closeTo(420.0, 1.0));

        // Rotate to landscape (1194x834 -> split pane opens).
        _setViewport(tester, const Size(1194, 834));
        await tester.pumpAndSettle();

        expect(find.byKey(LibraryScreen.quickLookPanelKey), findsOneWidget);
        final scrollableLandscape = tester.state<ScrollableState>(
          find.descendant(of: libraryList, matching: find.byType(Scrollable)),
        );
        expect(scrollableLandscape.position.pixels, closeTo(420.0, 1.0));

        // Tap a visible card in the scrolled list; scroll position stays intact.
        final visibleCard = find.byType(GameListCard).hitTestable().first;
        await tester.tap(visibleCard);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(LibraryScreen.quickLookPanelKey),
            matching: find.byType(GameDetailView),
          ),
          findsOneWidget,
        );
        expect(scrollableLandscape.position.pixels, closeTo(420.0, 1.0));

        // Rotate back to portrait (834x1194): scroll position stays intact.
        _setViewport(tester, const Size(834, 1194));
        await tester.pumpAndSettle();

        final scrollablePortraitAgain = tester.state<ScrollableState>(
          find.descendant(of: libraryList, matching: find.byType(Scrollable)),
        );
        expect(scrollablePortraitAgain.position.pixels, closeTo(420.0, 1.0));
      },
    );
  });

  group('Adaptive Home, Remote, and Devices tablet layouts', () {
    testWidgets(
      'Home lays out Hero alongside Instance controls and grid Recently Played on iPad Pro landscape',
      (tester) async {
        _setViewport(tester, const Size(1194, 834));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        final heroRect = tester.getRect(find.text('NOW PLAYING'));
        final controlsRect = tester.getRect(find.text('Instance controls'));
        expect(heroRect.left, lessThan(controlsRect.left));
        expect(find.text('Recently Played'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Remote centres controls cleanly on tablet portrait (768x1024) and landscape (1366x1024)',
      (tester) async {
        _setViewport(tester, const Size(768, 1024));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Remote'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Navigate up'), findsOneWidget);
        expect(find.text('Guide'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Switch to iPad Pro 12.9" landscape (1366x1024).
        _setViewport(tester, const Size(1366, 1024));
        await tester.pumpAndSettle();

        final dpadLeft = tester.getCenter(
          find.bySemanticsLabel('Navigate left'),
        );
        final viewPos = tester.getCenter(find.bySemanticsLabel('View'));
        final faceRight = tester.getCenter(find.bySemanticsLabel('Back'));

        expect(dpadLeft.dx, lessThan(viewPos.dx));
        expect(viewPos.dx, lessThan(faceRight.dx));
        // Deck is constrained cleanly instead of stretched across 1,366 dp.
        expect(
          faceRight.dx - dpadLeft.dx,
          lessThan(CaskadeBreakpoints.maxRemoteLandscapeWidth),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Devices lays out Paired devices beside Nearby on your network on iPad Pro landscape (1366x1024)',
      (tester) async {
        _setViewport(tester, const Size(1366, 1024));
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Devices'),
          ),
        );
        await tester.pumpAndSettle();

        final pairedRect = tester.getRect(find.text('Paired devices'));
        final nearbyRect = tester.getRect(find.text('Nearby on your network'));
        expect(pairedRect.left, lessThan(nearbyRect.left));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
