import 'package:caskade_app/app.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Home shows connected instance and running game', (tester) async {
    await tester.pumpWidget(CaskadeApp(transport: DemoCompanionTransport()));
    await tester.pumpAndSettle();

    expect(find.text('Living room TV'), findsWidgets);
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.text('Hades II'), findsWidgets);
  });

  testWidgets('Library filters, searches, and launches another game', (
    tester,
  ) async {
    await tester.pumpWidget(CaskadeApp(transport: DemoCompanionTransport()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    // Filter to Emulated games.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Emulated'));
    await tester.pumpAndSettle();
    expect(find.text('Metroid Prime'), findsOneWidget);
    expect(find.text('Celeste'), findsNothing);

    // Search within Emulated games.
    await tester.enterText(find.byType(TextField), 'Chrono');
    await tester.pumpAndSettle();
    expect(find.text('Chrono Trigger'), findsOneWidget);
    expect(find.text('Metroid Prime'), findsNothing);

    // Launch Chrono Trigger on Living room TV.
    await tester.tap(find.text('Play').first);
    await tester.pumpAndSettle();
    expect(find.text('Running now'), findsOneWidget);
  });

  testWidgets('Remote sends D-pad and Guide commands to active instance', (
    tester,
  ) async {
    await tester.pumpWidget(CaskadeApp(transport: DemoCompanionTransport()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guide'));
    await tester.pumpAndSettle();
    expect(find.text('Guide → Living room TV'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Navigate up'));
    await tester.pumpAndSettle();
    expect(find.text('Up → Living room TV'), findsOneWidget);
  });

  testWidgets('Devices tab pairs a nearby device via 6-digit code', (
    tester,
  ) async {
    await tester.pumpWidget(CaskadeApp(transport: DemoCompanionTransport()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Handheld Deck'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Handheld Deck'), findsOneWidget);
    await tester.tap(find.text('Pair…'));
    await tester.pumpAndSettle();

    expect(find.text('482 917'), findsOneWidget);
    await tester.tap(find.text('Codes match'));
    await tester.pumpAndSettle();

    // Handheld Deck is now paired and active.
    expect(find.text('Pair…'), findsNothing);
    expect(find.text('Handheld Deck'), findsWidgets);
  });
}
