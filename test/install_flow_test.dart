import 'dart:async';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/install_queue_store.dart';
import 'package:caskade_app/platform/deep_link_handler.dart';
import 'package:caskade_app/platform/qr_scanner_bridge.dart';
import 'package:caskade_app/screens/install_queue_screen.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/install_flow.dart';
import 'package:caskade_app/widgets/pairing_sheet.dart';
import 'package:caskade_app/widgets/qr_scanner_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _signedUrl =
    'https://cdn.example.com/games/celeste.zip?token=s3cr3t-signature';
const String _ticket = 'caskadepairabcdefghijklmnopqrstuvwxyz234567';
const String _pairingLink = 'caskade://pair?t=$_ticket&name=Studio%20PC';
const Key _queueButton = ValueKey<String>('install-queue-button');

String get _installDeepLink =>
    'caskade://install?url=${Uri.encodeComponent(_signedUrl)}';

class _FakeDeepLinkBridge extends DeepLinkBridge {
  _FakeDeepLinkBridge({this.initialLink});

  String? initialLink;
  final StreamController<String> _links = StreamController<String>.broadcast();

  void emitLink(String uri) => _links.add(uri);

  @override
  Future<String?> takeInitialLink() async {
    final link = initialLink;
    initialLink = null;
    return link;
  }

  @override
  Stream<String> get links => _links.stream;

  @override
  void dispose() {
    unawaited(_links.close());
  }
}

class _FakeQrScannerBridge extends QrScannerBridge {
  final StreamController<String> _codes = StreamController<String>.broadcast();

  void emitCode(String payload) => _codes.add(payload);

  @override
  Future<CameraPermissionState> checkCameraPermission() async =>
      CameraPermissionState.granted;

  @override
  Future<CameraPermissionState> requestCameraPermission() async =>
      CameraPermissionState.granted;

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}

  @override
  Stream<String> get scannedCodes => _codes.stream;

  @override
  void dispose() {
    unawaited(_codes.close());
  }
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(InstallConfirmSheet), matching: matching);

void _expectNoSecrets() {
  expect(find.textContaining('s3cr3t'), findsNothing);
  expect(find.textContaining('/games/'), findsNothing);
}

void main() {
  group('caskade://install deep links', () {
    testWidgets(
      'confirm before sending, show only the host, then report it was sent',
      (tester) async {
        final transport = DemoCompanionTransport();
        final deepLinks = _FakeDeepLinkBridge(initialLink: _installDeepLink);
        addTearDown(deepLinks.dispose);

        await tester.pumpWidget(
          CaskadeApp(transport: transport, deepLinkBridge: deepLinks),
        );
        await tester.pumpAndSettle();

        expect(find.byType(InstallConfirmSheet), findsOneWidget);
        expect(find.text('Install this game?'), findsOneWidget);
        expect(_inSheet(find.text('Download from cdn.example.com')), findsOne);
        expect(_inSheet(find.text('Living room TV')), findsOneWidget);
        expect(_inSheet(find.text('Den PC')), findsOneWidget);
        _expectNoSecrets();
        // Nothing is sent before confirmation.
        expect(transport.sentInstallRequests, isEmpty);

        await tester.tap(find.byKey(InstallConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(InstallConfirmSheet), findsNothing);
        expect(transport.sentInstallRequests, [
          ('demo-living-room-tv', _signedUrl),
        ]);
        expect(
          find.text('Sent to Living room TV. Confirm the install there.'),
          findsOneWidget,
        );
        _expectNoSecrets();
      },
    );

    testWidgets('refuses ?path= links with a clear message', (tester) async {
      final transport = DemoCompanionTransport();
      final deepLinks = _FakeDeepLinkBridge();
      addTearDown(deepLinks.dispose);

      await tester.pumpWidget(
        CaskadeApp(transport: transport, deepLinkBridge: deepLinks),
      );
      await tester.pumpAndSettle();

      deepLinks.emitLink('caskade://install?path=%2Fhome%2Fme%2Fgame.exe');
      await tester.pumpAndSettle();

      expect(find.text('Cannot install from this link'), findsOneWidget);
      expect(
        find.text(
          'Caskade cannot install from a file path. Use a web or magnet link.',
        ),
        findsOneWidget,
      );
      expect(find.byType(InstallConfirmSheet), findsNothing);
      expect(find.byType(PairingLinkConfirmDialog), findsNothing);
      expect(find.textContaining('game.exe'), findsNothing);
      expect(transport.sentInstallRequests, isEmpty);
    });
  });

  group('Install queue screen', () {
    testWidgets(
      'Add URL… queues for an offline desktop, shows the badge and persists',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('caskade_iq_widget_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final store = InstallQueueStore.openFile(
          '${dir.path}/install_queue.sqlite',
        );
        addTearDown(store.close);
        final transport = DemoCompanionTransport();

        await tester.pumpWidget(
          CaskadeApp(transport: transport, installQueueStore: store),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(_queueButton));
        await tester.pumpAndSettle();
        expect(find.byType(InstallQueueScreen), findsOneWidget);
        expect(find.text('Nothing waiting to install'), findsOneWidget);

        await tester.tap(find.text('Add URL…'));
        await tester.pumpAndSettle();
        expect(find.byType(InstallUrlDialog), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'file:///etc/passwd');
        await tester.tap(find.text('Continue…'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Caskade cannot install from a file path. Use a web or magnet link.',
          ),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), _signedUrl);
        await tester.tap(find.text('Continue…'));
        await tester.pumpAndSettle();
        expect(find.byType(InstallConfirmSheet), findsOneWidget);

        await tester.tap(_inSheet(find.text('Den PC')));
        await tester.pumpAndSettle();
        expect(
          _inSheet(find.textContaining('Den PC is offline.')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(InstallConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();

        expect(transport.sentInstallRequests, isEmpty);
        expect(
          find.text('Den PC is offline. Saved to the install queue.'),
          findsOneWidget,
        );
        expect(find.text('Queued'), findsOneWidget);
        expect(find.text('cdn.example.com'), findsWidgets);
        _expectNoSecrets();

        // Reloading the app from the same store keeps the request.
        await tester.pumpWidget(const SizedBox.shrink());
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          CaskadeApp(
            key: const ValueKey<String>('reloaded'),
            transport: DemoCompanionTransport(),
            installQueueStore: store,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.semantics.byLabel('Install queue, 1 request waiting'),
          findsOneWidget,
        );
        semantics.dispose();

        await tester.tap(find.byKey(_queueButton));
        await tester.pumpAndSettle();
        expect(find.text('Queued'), findsOneWidget);
        expect(find.text('Den PC'), findsOneWidget);
      },
    );

    testWidgets(
      'the unified scanner routes install links to install and pairing codes to pairing',
      (tester) async {
        final transport = DemoCompanionTransport();
        final qr = _FakeQrScannerBridge();
        addTearDown(qr.dispose);

        await tester.pumpWidget(
          CaskadeApp(transport: transport, qrScannerBridge: qr),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(_queueButton));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Scan QR code'));
        await tester.pumpAndSettle();
        expect(find.byType(QrScannerSheet), findsOneWidget);
        expect(find.text('Add URL instead…'), findsOneWidget);

        qr.emitCode('not a link at all');
        await tester.pumpAndSettle();
        expect(
          find.text(
            'That QR code is not a game download link or a Caskade pairing code.',
          ),
          findsOneWidget,
        );

        qr.emitCode('file:///etc/passwd');
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Caskade cannot install from a file path. Use a web or magnet link.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('passwd'), findsNothing);

        qr.emitCode(_signedUrl);
        await tester.pumpAndSettle();
        expect(find.byType(QrScannerSheet), findsNothing);
        expect(find.byType(InstallConfirmSheet), findsOneWidget);
        _expectNoSecrets();
        await tester.tap(find.byKey(InstallConfirmSheet.confirmButtonKey));
        await tester.pumpAndSettle();
        expect(transport.sentInstallRequests, hasLength(1));
        expect(find.text('Sent'), findsOneWidget);

        await tester.tap(find.byTooltip('Scan QR code'));
        await tester.pumpAndSettle();
        qr.emitCode(_pairingLink);
        await tester.pumpAndSettle();
        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Pair with Studio PC?'), findsOneWidget);
      },
    );

    testWidgets('Devices → Scan QR code… takes caskade://install codes too', (
      tester,
    ) async {
      final transport = DemoCompanionTransport();
      final qr = _FakeQrScannerBridge();
      addTearDown(qr.dispose);

      await tester.pumpWidget(
        CaskadeApp(transport: transport, qrScannerBridge: qr),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devices'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan QR code…'));
      await tester.pumpAndSettle();

      qr.emitCode(_installDeepLink);
      await tester.pumpAndSettle();

      expect(find.byType(InstallConfirmSheet), findsOneWidget);
      expect(_inSheet(find.text('Download from cdn.example.com')), findsOne);
      _expectNoSecrets();
    });
  });
}
