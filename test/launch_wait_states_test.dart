import 'dart:async';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/screens/game_detail_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:caskade_app/widgets/launch_wait_banner.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:flutter_test/flutter_test.dart';

/// Demo transport wrapper allowing tests to pause or fail `launchGame` and
/// `stopGame` via [Completer]s.
class _ControllableTransport extends DemoCompanionTransport {
  Completer<PairedInstance>? pendingLaunchCompleter;
  Completer<PairedInstance>? pendingStopCompleter;

  int launchCalls = 0;
  int stopCalls = 0;
  String? lastLaunchedGameId;
  String? lastLaunchedReleaseId;

  Future<PairedInstance> resolveLaunch(
    String instanceId,
    String gameId, {
    String? releaseId,
  }) {
    return super.launchGame(instanceId, gameId, releaseId: releaseId);
  }

  Future<PairedInstance> resolveStop(String instanceId) {
    return super.stopGame(instanceId);
  }

  @override
  Future<PairedInstance> launchGame(
    String instanceId,
    String gameId, {
    String? releaseId,
  }) {
    launchCalls += 1;
    lastLaunchedGameId = gameId;
    lastLaunchedReleaseId = releaseId;
    final completer = pendingLaunchCompleter;
    if (completer != null) {
      pendingLaunchCompleter = null;
      return completer.future;
    }
    return super.launchGame(instanceId, gameId, releaseId: releaseId);
  }

  @override
  Future<PairedInstance> stopGame(String instanceId) {
    stopCalls += 1;
    final completer = pendingStopCompleter;
    if (completer != null) {
      pendingStopCompleter = null;
      return completer.future;
    }
    return super.stopGame(instanceId);
  }
}

void main() {
  group('CompanionController launch & stop wait states', () {
    test(
      'launchGame tracks pending launch, flips awaitingHostConfirmation after delay, and clears on success',
      () async {
        final transport = _ControllableTransport();
        final controller = CompanionController(
          transport: transport,
          launchGuidanceDelay: const Duration(milliseconds: 40),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final completer = Completer<PairedInstance>();
        transport.pendingLaunchCompleter = completer;

        final launchFuture = controller.launchGame('celeste');
        expect(controller.isLaunching, isTrue);
        expect(controller.launchingGameId, 'celeste');
        expect(controller.launchingGameTitle, 'Celeste');
        expect(controller.isLaunchingGame('celeste'), isTrue);
        expect(controller.pendingLaunch?.awaitingHostConfirmation, isFalse);

        // Concurrent launch requests while one is pending are ignored cleanly.
        final secondAttempt = await controller.launchGame('hollow-knight');
        expect(secondAttempt, isFalse);
        expect(transport.launchCalls, 1);

        // After the guidance delay, awaitingHostConfirmation becomes true.
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(controller.pendingLaunch?.awaitingHostConfirmation, isTrue);

        final updated = await transport.resolveLaunch(
          'demo-living-room-tv',
          'celeste',
        );
        completer.complete(updated);

        final ok = await launchFuture;
        expect(ok, isTrue);
        expect(controller.isLaunching, isFalse);
        expect(controller.pendingLaunch, isNull);
        expect(controller.launchingGameId, isNull);
        expect(controller.runningGame?.id, 'celeste');
        expect(controller.errorMessage, isNull);
      },
    );

    test(
      'launchGame surfaces CommandRefusedException message verbatim and clears pending state',
      () async {
        final transport = _ControllableTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        const reason = 'Admin PIN was not entered on Living room TV';
        final completer = Completer<PairedInstance>();
        transport.pendingLaunchCompleter = completer;

        final launchFuture = controller.launchGame('celeste');
        expect(controller.isLaunching, isTrue);

        completer.completeError(const CommandRefusedException(reason));

        final ok = await launchFuture;
        expect(ok, isFalse);
        expect(controller.isLaunching, isFalse);
        expect(controller.pendingLaunch, isNull);
        expect(controller.errorMessage, reason);
      },
    );

    test(
      'stopRunningGame tracks isStoppingGame while in flight and handles refusal verbatim',
      () async {
        final transport = _ControllableTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        final refusedStop = Completer<PairedInstance>();
        transport.pendingStopCompleter = refusedStop;

        final firstStop = controller.stopRunningGame();
        expect(controller.isStoppingGame, isTrue);
        expect(controller.isStoppingOnActiveInstance, isTrue);
        expect(controller.isStoppingGameById('hades-ii'), isTrue);

        // Double-tapping Stop while already stopping is ignored.
        final duplicateStop = await controller.stopRunningGame();
        expect(duplicateStop, isFalse);
        expect(transport.stopCalls, 1);

        const refusal = 'Could not stop Hades II on Living room TV';
        refusedStop.completeError(const CommandRefusedException(refusal));

        final firstResult = await firstStop;
        expect(firstResult, isFalse);
        expect(controller.isStoppingGame, isFalse);
        expect(controller.errorMessage, refusal);
        expect(controller.runningGame?.id, 'hades-ii');

        final okStop = Completer<PairedInstance>();
        transport.pendingStopCompleter = okStop;
        final secondStop = controller.stopRunningGame();
        expect(controller.isStoppingGame, isTrue);

        okStop.complete(await transport.resolveStop('demo-living-room-tv'));
        final secondResult = await secondStop;
        expect(secondResult, isTrue);
        expect(controller.isStoppingGame, isFalse);
        expect(controller.runningGame, isNull);
        expect(controller.errorMessage, isNull);
      },
    );
  });

  group('Launch wait states & Stop confirmation UI', () {
    testWidgets(
      'shows non-blocking Starting… state on Library card and Home hero with desktop guidance banner',
      (tester) async {
        final transport = _ControllableTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final completer = Completer<PairedInstance>();
        transport.pendingLaunchCompleter = completer;

        final celesteCard = find.ancestor(
          of: find.text('Celeste'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(of: celesteCard, matching: find.text('Play')),
        );
        await tester.pump();

        // GameListCard shows both Starting… pill and progress button.
        expect(
          find.descendant(
            of: celesteCard,
            matching: find.byType(StartingStatusBadge),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: celesteCard, matching: find.text('Starting…')),
          findsNWidgets(2),
        );

        // Guidance banner is visible on Library while awaiting host confirmation.
        expect(find.byType(LaunchWaitBanner), findsOneWidget);
        expect(find.text('Starting Celeste…'), findsOneWidget);
        expect(
          find.textContaining('admin PIN, launch choice, or save conflict'),
          findsOneWidget,
        );

        // Launch is non-blocking: user can switch to Home while still waiting.
        await tester.tap(find.text('Home'));
        await tester.pump();

        expect(find.text('STARTING'), findsOneWidget);
        expect(find.byType(LaunchWaitBanner), findsOneWidget);
        expect(find.byType(StartingStatusBadge), findsOneWidget);
        expect(find.text('Starting…'), findsWidgets);

        // After the guidance threshold elapses, banner highlights host wait.
        await tester.pump(const Duration(milliseconds: 1300));
        expect(find.text('Waiting for Living room TV'), findsOneWidget);
        expect(
          find.textContaining(
            'asking for an admin PIN, launch choice, or save conflict',
          ),
          findsOneWidget,
        );

        // Completing the launch transitions smoothly to NOW PLAYING.
        completer.complete(
          await transport.resolveLaunch('demo-living-room-tv', 'celeste'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LaunchWaitBanner), findsNothing);
        expect(find.byType(StartingStatusBadge), findsNothing);
        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Celeste'), findsWidgets);
      },
    );

    testWidgets(
      'surfaces CommandRefusedException refusal reason verbatim and clears Starting…',
      (tester) async {
        final transport = _ControllableTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final completer = Completer<PairedInstance>();
        transport.pendingLaunchCompleter = completer;

        final celesteCard = find.ancestor(
          of: find.text('Celeste'),
          matching: find.byType(GameListCard),
        );
        await tester.tap(
          find.descendant(of: celesteCard, matching: find.text('Play')),
        );
        await tester.pump();

        expect(find.byType(LaunchWaitBanner), findsOneWidget);

        const refusalReason = 'Admin PIN was not entered on Living room TV';
        completer.completeError(const CommandRefusedException(refusalReason));
        await tester.pumpAndSettle();

        // Refusal reason is shown verbatim (without "Exception: " prefix).
        expect(find.text(refusalReason), findsOneWidget);
        expect(find.textContaining('Exception:'), findsNothing);
        expect(find.byType(LaunchWaitBanner), findsNothing);
        expect(
          find.descendant(
            of: celesteCard,
            matching: find.byType(StartingStatusBadge),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: celesteCard, matching: find.text('Play')),
          findsOneWidget,
        );

        // User can dismiss the refusal notice.
        await tester.tap(find.byTooltip('Dismiss notice'));
        await tester.pumpAndSettle();
        expect(find.text(refusalReason), findsNothing);
      },
    );

    testWidgets(
      'Home confirms before stopping and shows Stopping… while in flight',
      (tester) async {
        final transport = _ControllableTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        expect(find.text('NOW PLAYING'), findsOneWidget);

        // Tap Stop… and cancel.
        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();

        expect(find.text('Stop Hades II?'), findsOneWidget);
        expect(
          find.textContaining('This ends Hades II on Living room TV.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();

        expect(transport.stopCalls, 0);
        expect(find.text('NOW PLAYING'), findsOneWidget);

        // Tap Stop… and confirm with an in-flight stop completer.
        final stopCompleter = Completer<PairedInstance>();
        transport.pendingStopCompleter = stopCompleter;

        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop'));
        await tester.pump();

        expect(transport.stopCalls, 1);
        expect(find.text('STOPPING'), findsOneWidget);
        expect(find.byType(StoppingStatusBadge), findsOneWidget);
        expect(find.text('Stopping…'), findsNWidgets(2));

        stopCompleter.complete(
          await transport.resolveStop('demo-living-room-tv'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StoppingStatusBadge), findsNothing);
        expect(find.text('NOW PLAYING'), findsNothing);
        expect(find.text('CONTINUE PLAYING'), findsOneWidget);
        expect(find.text('Play on Living room TV'), findsOneWidget);
      },
    );

    testWidgets(
      'Library card and detail sheet confirm before stopping and show Stopping…',
      (tester) async {
        final transport = _ControllableTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final hadesCard = find.ancestor(
          of: find.text('Hades II'),
          matching: find.byType(GameListCard),
        );

        // Card Stop… opens confirmation dialog; cancelling keeps game running.
        await tester.tap(
          find.descendant(of: hadesCard, matching: find.text('Stop…')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Stop Hades II?'), findsOneWidget);
        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();

        expect(transport.stopCalls, 0);
        expect(
          find.descendant(of: hadesCard, matching: find.text('Running now')),
          findsOneWidget,
        );

        // Open game detail screen and verify its Stop… button also confirms.
        await tester.tap(
          find.descendant(of: hadesCard, matching: find.text('Hades II')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GameDetailScreen), findsOneWidget);

        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();

        expect(find.text('Stop Hades II?'), findsOneWidget);
        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();
        expect(transport.stopCalls, 0);

        // Confirm from the detail screen while StopGame is in flight.
        final stopCompleter = Completer<PairedInstance>();
        transport.pendingStopCompleter = stopCompleter;

        await tester.tap(find.text('Stop…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop'));
        await tester.pump();

        expect(transport.stopCalls, 1);
        expect(find.byType(StoppingStatusBadge), findsOneWidget);
        expect(find.text('Stopping…'), findsNWidgets(2));

        stopCompleter.complete(
          await transport.resolveStop('demo-living-room-tv'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StoppingStatusBadge), findsNothing);
        expect(find.text('Running now'), findsNothing);
        expect(find.text('Play on Living room TV'), findsOneWidget);

        // Return to Library and confirm the card reflects the stopped state.
        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: hadesCard,
            matching: find.byType(StoppingStatusBadge),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: hadesCard, matching: find.text('Running now')),
          findsNothing,
        );
        expect(
          find.descendant(of: hadesCard, matching: find.text('Play')),
          findsOneWidget,
        );
      },
    );
  });
}
