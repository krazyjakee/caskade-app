import 'dart:async';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/platform/deep_link_handler.dart';
import 'package:caskade_app/platform/qr_scanner_bridge.dart';
import 'package:caskade_app/screens/devices_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/pairing_sheet.dart';
import 'package:caskade_app/widgets/qr_scanner_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _sampleTicket = 'caskadepairabcdefghijklmnopqrstuvwxyz234567';
const String _sampleLinkWithName =
    'caskade://pair?t=$_sampleTicket&name=Living%20Room%20PC';
const String _sampleEndpointId =
    'ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c';

class _FakeDeepLinkBridge extends DeepLinkBridge {
  _FakeDeepLinkBridge({this.initialLink});

  String? initialLink;
  final StreamController<String> _links = StreamController<String>.broadcast();

  void emitLink(String uri) {
    _links.add(uri);
  }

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
  _FakeQrScannerBridge({
    this.permissionState = CameraPermissionState.granted,
    CameraPermissionState? requestResult,
  }) : _requestResult = requestResult;

  CameraPermissionState permissionState;
  final CameraPermissionState? _requestResult;

  int checkCalls = 0;
  int requestCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int openSettingsCalls = 0;

  final StreamController<String> _codes = StreamController<String>.broadcast();

  void emitCode(String payload) {
    _codes.add(payload);
  }

  @override
  Future<CameraPermissionState> checkCameraPermission() async {
    checkCalls += 1;
    return permissionState;
  }

  @override
  Future<CameraPermissionState> requestCameraPermission() async {
    requestCalls += 1;
    final next = _requestResult ?? permissionState;
    permissionState = next;
    return next;
  }

  @override
  Future<void> startScan() async {
    startCalls += 1;
  }

  @override
  Future<void> stopScan() async {
    stopCalls += 1;
  }

  @override
  Stream<String> get scannedCodes => _codes.stream;

  @override
  Future<void> openAppSettings() async {
    openSettingsCalls += 1;
  }

  @override
  void dispose() {
    unawaited(_codes.close());
  }
}

class _RecordingDemoTransport extends DemoCompanionTransport {
  int acceptPairingLinkCalls = 0;

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) {
    acceptPairingLinkCalls += 1;
    return super.acceptPairingLink(rawLink);
  }
}

void main() {
  group('PairingLinkParser & PairingLinkInspector', () {
    test(
      'parses name hint, validates links, and redacts secret tokens',
      () async {
        expect(PairingLinkParser.isPairingUri(_sampleLinkWithName), isTrue);
        expect(PairingLinkParser.looksValid(_sampleLinkWithName), isTrue);
        expect(
          PairingLinkParser.extractDisplayNameHint(_sampleLinkWithName),
          'Living Room PC',
        );
        expect(
          PairingLinkParser.extractDisplayNameHint(
            'caskade://pair?t=$_sampleTicket&name=caskadepairsecret1234567890',
          ),
          isNull,
        );

        final redacted = PairingLinkParser.redact(
          'Failed for $_sampleLinkWithName and $_sampleTicket',
        );
        expect(redacted, isNot(contains(_sampleTicket)));
        expect(redacted, contains(PairingLinkParser.redactedPlaceholder));

        final preview = await PairingLinkInspector.inspect(
          _sampleLinkWithName,
          inspectEndpointId: (_) async => _sampleEndpointId,
        );
        expect(preview.isValid, isTrue);
        expect(preview.deviceName, 'Living Room PC');
        expect(preview.endpointId, _sampleEndpointId);
        expect(preview.targetLabel, 'Living Room PC');
        expect(preview.shortEndpointId, 'ea4a6c63…46d22c');
        expect(preview.toString(), isNot(contains(_sampleTicket)));

        final leakedErrorPreview = await PairingLinkInspector.inspect(
          _sampleLinkWithName,
          inspectEndpointId: (raw) async =>
              throw FormatException('Expired token in $raw'),
        );
        expect(leakedErrorPreview.isValid, isFalse);
        expect(leakedErrorPreview.errorMessage, isNot(contains(_sampleTicket)));
        expect(
          leakedErrorPreview.errorMessage,
          contains(PairingLinkParser.redactedPlaceholder),
        );
      },
    );

    test('QrScanSheetResult.toString redacts raw pairing payloads', () {
      const result = QrScanSheetResult.scanned(_sampleLinkWithName);
      expect(result.toString(), isNot(contains(_sampleTicket)));
      expect(
        result.toString(),
        contains(PairingLinkParser.redactedPlaceholder),
      );
    });
  });

  group('OS deep-link capture and confirmation', () {
    testWidgets(
      'cold-start caskade://pair link shows confirmation dialog, never auto-pairs, and respects Cancel vs Pair',
      (tester) async {
        // 1. Cold start -> Cancel aborts without pairing.
        final cancelBridge = _FakeDeepLinkBridge(
          initialLink: _sampleLinkWithName,
        );
        final cancelTransport = _RecordingDemoTransport();
        addTearDown(cancelBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(transport: cancelTransport, deepLinkBridge: cancelBridge),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Pair with Living Room PC?'), findsOneWidget);
        // Raw ticket must never appear anywhere in the dialog or UI.
        expect(find.textContaining(_sampleTicket), findsNothing);
        expect(find.textContaining('caskade://pair'), findsNothing);
        // Never auto-pairs before confirmation.
        expect(cancelTransport.acceptPairingLinkCalls, 0);

        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsNothing);
        expect(cancelTransport.acceptPairingLinkCalls, 0);

        // 2. Cold start -> Pair pairs the device after one confirmation tap.
        final pairBridge = _FakeDeepLinkBridge(
          initialLink: _sampleLinkWithName,
        );
        final pairTransport = _RecordingDemoTransport();
        addTearDown(pairBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            key: const ValueKey<String>('cold-start-pair'),
            transport: pairTransport,
            deepLinkBridge: pairBridge,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Pair with Living Room PC?'), findsOneWidget);
        expect(pairTransport.acceptPairingLinkCalls, 0);

        await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsNothing);
        expect(pairTransport.acceptPairingLinkCalls, 1);
        expect(find.text('Living Room PC'), findsWidgets);
      },
    );

    testWidgets(
      'warm-resume caskade://pair link presents confirmation dialog naming inspected device and pairs on tap',
      (tester) async {
        final deepLinkBridge = _FakeDeepLinkBridge();
        final transport = _RecordingDemoTransport();
        addTearDown(deepLinkBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: transport,
            deepLinkBridge: deepLinkBridge,
            linkInspector: (rawLink) => PairingLinkInspector.inspect(
              rawLink,
              inspectEndpointId: (_) async => _sampleEndpointId,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsNothing);

        // Emit warm-resume link without &name= so peer ID names the target.
        deepLinkBridge.emitLink('caskade://pair?t=$_sampleTicket');
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Pair with ea4a6c63…46d22c?'), findsOneWidget);
        expect(find.text('ea4a6c63…46d22c'), findsOneWidget);
        expect(find.textContaining(_sampleTicket), findsNothing);
        expect(transport.acceptPairingLinkCalls, 0);

        await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsNothing);
        expect(transport.acceptPairingLinkCalls, 1);
        expect(find.text('Studio Laptop'), findsWidgets);
      },
    );

    testWidgets(
      'invalid deep link shows plain-English error without leaking the raw token',
      (tester) async {
        const malformedToken = 'caskadepair0189leakedsecret999999999';
        const malformedUri = 'caskade://pair?t=$malformedToken';
        final deepLinkBridge = _FakeDeepLinkBridge(initialLink: malformedUri);
        final transport = _RecordingDemoTransport();
        addTearDown(deepLinkBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(transport: transport, deepLinkBridge: deepLinkBridge),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Invalid pairing link'), findsOneWidget);
        expect(
          find.textContaining('does not look like a Caskade pairing link'),
          findsOneWidget,
        );
        expect(find.textContaining(malformedToken), findsNothing);
        expect(find.textContaining('caskade://pair'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Pair'), findsNothing);
        expect(transport.acceptPairingLinkCalls, 0);

        await tester.tap(find.widgetWithText(FilledButton, 'Close'));
        await tester.pumpAndSettle();
        expect(find.byType(PairingLinkConfirmDialog), findsNothing);
      },
    );
  });

  group('QR code scanner flow on DevicesScreen', () {
    testWidgets(
      'Scan QR code… opens viewfinder, rejects non-Caskade codes cleanly, and confirms before pairing',
      (tester) async {
        final qrBridge = _FakeQrScannerBridge(
          permissionState: CameraPermissionState.granted,
        );
        final transport = _RecordingDemoTransport();
        addTearDown(qrBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(transport: transport, qrScannerBridge: qrBridge),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        expect(find.text('Scan QR code…'), findsOneWidget);
        expect(find.text('Pair with link…'), findsOneWidget);

        await tester.tap(find.text('Scan QR code…'));
        await tester.pumpAndSettle();

        expect(find.byKey(QrScannerSheet.viewfinderKey), findsOneWidget);
        expect(find.text('Camera ready'), findsOneWidget);
        expect(qrBridge.startCalls, 1);

        // Non-Caskade QR payload shows inline notice without leaking payload.
        const randomQr = 'https://not-caskade.example/secret-code-12345';
        qrBridge.emitCode(randomQr);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('not a Caskade pairing code'),
          findsOneWidget,
        );
        expect(find.textContaining(randomQr), findsNothing);
        expect(transport.acceptPairingLinkCalls, 0);

        // Valid Caskade QR payload closes scanner and opens confirmation dialog.
        qrBridge.emitCode(_sampleLinkWithName);
        await tester.pumpAndSettle();

        expect(find.byType(QrScannerSheet), findsNothing);
        expect(qrBridge.stopCalls, greaterThanOrEqualTo(1));
        expect(find.byType(PairingLinkConfirmDialog), findsOneWidget);
        expect(find.text('Pair with Living Room PC?'), findsOneWidget);
        expect(find.textContaining(_sampleTicket), findsNothing);
        expect(transport.acceptPairingLinkCalls, 0);

        await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
        await tester.pumpAndSettle();

        expect(transport.acceptPairingLinkCalls, 1);
        expect(find.text('Living Room PC'), findsWidgets);
      },
    );

    testWidgets(
      'denied and unavailable camera permission offer graceful fallback to Paste link instead…',
      (tester) async {
        // 1. Denied camera permission -> shows Try again and Paste link instead…
        final deniedBridge = _FakeQrScannerBridge(
          permissionState: CameraPermissionState.denied,
          requestResult: CameraPermissionState.denied,
        );
        addTearDown(deniedBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            qrScannerBridge: deniedBridge,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Scan QR code…'));
        await tester.pumpAndSettle();

        expect(find.text('Camera permission needed'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Paste link instead…'), findsOneWidget);
        expect(deniedBridge.startCalls, 0);

        await tester.tap(find.text('Paste link instead…'));
        await tester.pumpAndSettle();

        expect(find.byType(QrScannerSheet), findsNothing);
        expect(find.byType(PairingLinkDialog), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        // 2. Permanently denied -> shows Open settings + Paste link instead…
        final blockedBridge = _FakeQrScannerBridge(
          permissionState: CameraPermissionState.permanentlyDenied,
        );
        addTearDown(blockedBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            key: const ValueKey<String>('blocked-camera'),
            transport: DemoCompanionTransport(),
            qrScannerBridge: blockedBridge,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Scan QR code…'));
        await tester.pumpAndSettle();

        expect(find.text('Camera access is turned off'), findsOneWidget);
        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();
        expect(blockedBridge.openSettingsCalls, 1);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // 3. Unavailable camera -> shows Camera unavailable + Paste link instead…
        final unavailableBridge = _FakeQrScannerBridge(
          permissionState: CameraPermissionState.unavailable,
        );
        addTearDown(unavailableBridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            key: const ValueKey<String>('unavailable-camera'),
            transport: DemoCompanionTransport(),
            qrScannerBridge: unavailableBridge,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Scan QR code…'));
        await tester.pumpAndSettle();

        expect(find.text('Camera unavailable'), findsOneWidget);
        await tester.tap(find.text('Paste link instead…'));
        await tester.pumpAndSettle();
        expect(find.byType(PairingLinkDialog), findsOneWidget);
      },
    );

    testWidgets(
      'DevicesScreen pairing buttons wrap without overflow at 360px and 2x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final controller = CompanionController(
          transport: DemoCompanionTransport(),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(2.0),
              ),
              child: Scaffold(body: DevicesScreen(controller: controller)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Scan QR code…'), findsOneWidget);
        expect(find.text('Pair with link…'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('MethodChannel bridges & native manifest declarations', () {
    testWidgets(
      'MethodChannelDeepLinkBridge handles MissingPluginException and native callbacks',
      (tester) async {
        const channel = MethodChannel('dev.caskade.app/deep_links_test');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          channel,
          (_) => throw MissingPluginException('No implementation'),
        );
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final missingBridge = MethodChannelDeepLinkBridge(channel: channel);
        addTearDown(missingBridge.dispose);
        expect(await missingBridge.takeInitialLink(), isNull);

        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'takeInitialLink') {
            return _sampleLinkWithName;
          }
          return null;
        });

        final received = <String>[];
        final sub = missingBridge.links.listen(received.add);
        addTearDown(sub.cancel);

        expect(await missingBridge.takeInitialLink(), _sampleLinkWithName);

        const codec = StandardMethodCodec();
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(
            const MethodCall('onLink', _sampleLinkWithName),
          ),
          (_) {},
        );
        expect(received, [_sampleLinkWithName]);
      },
    );

    testWidgets(
      'MethodChannelQrScannerBridge handles MissingPluginException and native callbacks',
      (tester) async {
        const channel = MethodChannel('dev.caskade.app/qr_scanner_test');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          channel,
          (_) => throw MissingPluginException('No implementation'),
        );
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final bridge = MethodChannelQrScannerBridge(channel: channel);
        addTearDown(bridge.dispose);

        expect(
          await bridge.checkCameraPermission(),
          CameraPermissionState.unavailable,
        );
        expect(
          await bridge.requestCameraPermission(),
          CameraPermissionState.unavailable,
        );
        await expectLater(bridge.startScan(), completes);
        await expectLater(bridge.stopScan(), completes);

        messenger.setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            'checkCameraPermission' => 'denied',
            'requestCameraPermission' => 'granted',
            _ => null,
          };
        });

        expect(
          await bridge.checkCameraPermission(),
          CameraPermissionState.denied,
        );
        expect(
          await bridge.requestCameraPermission(),
          CameraPermissionState.granted,
        );

        final scanned = <String>[];
        final sub = bridge.scannedCodes.listen(scanned.add);
        addTearDown(sub.cancel);

        const codec = StandardMethodCodec();
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(
            const MethodCall('onQrCode', _sampleLinkWithName),
          ),
          (_) {},
        );
        expect(scanned, [_sampleLinkWithName]);
      },
    );

    test(
      'iOS Info.plist and AndroidManifest.xml declare camera permission with optional hardware feature',
      () {
        final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
        expect(infoPlist, contains('<key>NSCameraUsageDescription</key>'));
        expect(
          infoPlist,
          contains(
            'Caskade uses the camera only to scan QR codes: a pairing code shown by your Caskade computer, or a game link to install on it. Images are processed on-device and never stored or sent anywhere.',
          ),
        );

        final manifest = File(
          'android/app/src/main/AndroidManifest.xml',
        ).readAsStringSync();
        expect(
          manifest,
          contains(
            '<uses-permission android:name="android.permission.CAMERA" />',
          ),
        );
        expect(manifest, contains('android:name="android.hardware.camera"'));
        expect(manifest, contains('android:required="false"'));
        expect(
          manifest,
          contains('<data android:scheme="caskade" android:host="pair" />'),
        );
      },
    );
  });
}
