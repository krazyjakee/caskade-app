import 'dart:async';
import 'dart:io';

import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/platform/qr_scanner_bridge.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/widgets/qr_scanner_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Fake bridge whose runtime prompt stays open until the test answers it.
class _PromptingQrBridge extends QrScannerBridge {
  _PromptingQrBridge(this.permissionState);

  CameraPermissionState permissionState;
  Completer<CameraPermissionState>? _prompt;

  int checkCalls = 0;
  int requestCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int openSettingsCalls = 0;

  final StreamController<String> _codes = StreamController<String>.broadcast();

  /// Answers the open runtime permission prompt.
  void answerPrompt(CameraPermissionState result) {
    permissionState = result;
    _prompt!.complete(result);
    _prompt = null;
  }

  bool get isPromptOpen => _prompt != null;

  @override
  Future<CameraPermissionState> checkCameraPermission() async {
    checkCalls += 1;
    return permissionState;
  }

  @override
  Future<CameraPermissionState> requestCameraPermission() {
    requestCalls += 1;
    final prompt = Completer<CameraPermissionState>();
    _prompt = prompt;
    return prompt.future;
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

const Key _fakePreviewKey = ValueKey<String>('fake-camera-preview');

Future<void> _pumpSheet(WidgetTester tester, QrScannerBridge bridge) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: caskadeLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: CaskadeTheme.nexus(),
      home: Scaffold(
        body: QrScannerSheet(
          bridge: bridge,
          // Deterministic stand-in for the native platform view.
          previewBuilder: (_) =>
              const ColoredBox(key: _fakePreviewKey, color: Color(0xFF000000)),
        ),
      ),
    ),
  );
}

void _setLifecycle(WidgetTester tester, AppLifecycleState state) {
  tester.binding.handleAppLifecycleStateChanged(state);
}

void main() {
  group('QrScannerSheet camera permission and lifecycle', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized()
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets(
      'granting the runtime prompt starts the live viewfinder without a restart',
      (tester) async {
        final bridge = _PromptingQrBridge(CameraPermissionState.denied);
        addTearDown(bridge.dispose);

        await _pumpSheet(tester, bridge);
        await tester.pump();

        // Waiting on the OS prompt.
        expect(bridge.isPromptOpen, isTrue);
        expect(find.text('Checking camera access…'), findsOneWidget);
        expect(find.byKey(QrScannerSheet.viewfinderKey), findsNothing);
        expect(bridge.startCalls, 0);

        // The prompt makes the app inactive; that must not disturb the flow.
        _setLifecycle(tester, AppLifecycleState.inactive);
        bridge.answerPrompt(CameraPermissionState.granted);
        _setLifecycle(tester, AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.text('Checking camera access…'), findsNothing);
        expect(find.byKey(QrScannerSheet.viewfinderKey), findsOneWidget);
        expect(find.byKey(QrScannerSheet.livePreviewKey), findsOneWidget);
        expect(find.byKey(_fakePreviewKey), findsOneWidget);
        expect(find.text('Camera ready'), findsOneWidget);
        expect(bridge.requestCalls, 1);
        expect(bridge.startCalls, 1);
      },
    );

    testWidgets(
      'denied and permanently denied prompts show their panels without scanning',
      (tester) async {
        final denied = _PromptingQrBridge(CameraPermissionState.denied);
        addTearDown(denied.dispose);

        await _pumpSheet(tester, denied);
        await tester.pump();
        denied.answerPrompt(CameraPermissionState.denied);
        await tester.pumpAndSettle();

        expect(find.text('Camera permission needed'), findsOneWidget);
        expect(find.byKey(QrScannerSheet.viewfinderKey), findsNothing);
        expect(denied.startCalls, 0);

        // Try again prompts once more; granting then starts scanning.
        await tester.tap(find.text('Try again'));
        await tester.pump();
        expect(denied.isPromptOpen, isTrue);
        denied.answerPrompt(CameraPermissionState.granted);
        await tester.pumpAndSettle();
        expect(find.byKey(QrScannerSheet.livePreviewKey), findsOneWidget);
        expect(denied.startCalls, 1);

        final blocked = _PromptingQrBridge(CameraPermissionState.denied);
        addTearDown(blocked.dispose);

        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpSheet(tester, blocked);
        await tester.pump();
        blocked.answerPrompt(CameraPermissionState.permanentlyDenied);
        await tester.pumpAndSettle();

        expect(find.text('Camera access is turned off'), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expect(blocked.startCalls, 0);
      },
    );

    testWidgets(
      'returning from system settings with access granted starts scanning',
      (tester) async {
        final bridge = _PromptingQrBridge(
          CameraPermissionState.permanentlyDenied,
        );
        addTearDown(bridge.dispose);

        await _pumpSheet(tester, bridge);
        await tester.pumpAndSettle();
        expect(find.text('Camera access is turned off'), findsOneWidget);

        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();
        expect(bridge.openSettingsCalls, 1);

        // Leave for settings and come back without enabling the camera:
        // Android reports plain "denied", but the settings guidance stays.
        _setLifecycle(tester, AppLifecycleState.inactive);
        _setLifecycle(tester, AppLifecycleState.hidden);
        _setLifecycle(tester, AppLifecycleState.paused);
        bridge.permissionState = CameraPermissionState.denied;
        _setLifecycle(tester, AppLifecycleState.hidden);
        _setLifecycle(tester, AppLifecycleState.inactive);
        _setLifecycle(tester, AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.text('Camera access is turned off'), findsOneWidget);
        expect(bridge.startCalls, 0);

        // Enable the camera in settings, then return.
        _setLifecycle(tester, AppLifecycleState.inactive);
        _setLifecycle(tester, AppLifecycleState.hidden);
        _setLifecycle(tester, AppLifecycleState.paused);
        bridge.permissionState = CameraPermissionState.granted;
        _setLifecycle(tester, AppLifecycleState.hidden);
        _setLifecycle(tester, AppLifecycleState.inactive);
        _setLifecycle(tester, AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.text('Camera access is turned off'), findsNothing);
        expect(find.byKey(QrScannerSheet.viewfinderKey), findsOneWidget);
        expect(find.byKey(QrScannerSheet.livePreviewKey), findsOneWidget);
        expect(bridge.startCalls, 1);
        // Resuming re-checks only; it never prompts.
        expect(bridge.requestCalls, 0);
      },
    );

    testWidgets('backgrounding stops the camera and resuming restarts it', (
      tester,
    ) async {
      final bridge = _PromptingQrBridge(CameraPermissionState.granted);
      addTearDown(bridge.dispose);

      await _pumpSheet(tester, bridge);
      await tester.pumpAndSettle();
      expect(bridge.startCalls, 1);
      expect(find.byKey(QrScannerSheet.livePreviewKey), findsOneWidget);

      // Inactive alone (prompts, notification shade) keeps scanning.
      _setLifecycle(tester, AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(bridge.stopCalls, 0);

      _setLifecycle(tester, AppLifecycleState.hidden);
      _setLifecycle(tester, AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(bridge.stopCalls, 1);

      _setLifecycle(tester, AppLifecycleState.hidden);
      _setLifecycle(tester, AppLifecycleState.inactive);
      _setLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(bridge.startCalls, 2);
      expect(bridge.stopCalls, 1);
      expect(find.byKey(QrScannerSheet.livePreviewKey), findsOneWidget);

      // Closing the sheet releases the camera.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(bridge.stopCalls, 2);
    });

    testWidgets(
      'bridges without a native preview keep the static placeholder',
      (tester) async {
        final bridge = _PromptingQrBridge(CameraPermissionState.granted);
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: caskadeLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: CaskadeTheme.nexus(),
            home: Scaffold(body: QrScannerSheet(bridge: bridge)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(QrScannerSheet.viewfinderKey), findsOneWidget);
        expect(find.byKey(QrScannerSheet.livePreviewKey), findsNothing);
        expect(find.byIcon(Icons.qr_code_scanner_rounded), findsOneWidget);
        expect(bridge.startCalls, 1);
      },
    );
  });

  group('Native QR scanner wiring', () {
    test('MainActivity creates each channel handler exactly once', () {
      final source = File(
        'android/app/src/main/kotlin/dev/caskade/caskade_app/MainActivity.kt',
      ).readAsStringSync();

      // Every handler is constructed in exactly one place: the guarded
      // ensureHandlersInitialized() helper shared by onCreate and
      // configureFlutterEngine, so the instance bound to each MethodChannel
      // is the one receiving permission results, intents and cleanup.
      const handlers = <String, String>{
        'activeSessionNotifier': 'ActiveSessionNotifier(this)',
        'secureKeystoreChannelHandler': 'SecureKeystoreChannel(this)',
        'multicastLockChannelHandler': 'MulticastLockChannel(this)',
        'deepLinkChannelHandler': 'DeepLinkChannel()',
        'qrScannerChannelHandler': 'QrScannerChannel(this)',
        'networkMonitorChannelHandler': 'NetworkMonitorChannel(this)',
      };
      final helper = _kotlinFunctionBody(source, 'ensureHandlersInitialized');
      for (final MapEntry(key: field, value: constructor) in handlers.entries) {
        expect(
          RegExp('\\b$field\\s*=').allMatches(source),
          hasLength(1),
          reason: '$field must be assigned exactly once',
        );
        expect(
          helper,
          contains('if (!::$field.isInitialized) {\n'),
          reason: '$field must be created behind an isInitialized guard',
        );
        expect(helper, contains('$field = $constructor'));
      }

      final onCreate = _kotlinFunctionBody(source, 'onCreate');
      expect(onCreate, contains('ensureHandlersInitialized()'));
      final configure = _kotlinFunctionBody(source, 'configureFlutterEngine');
      expect(configure, contains('ensureHandlersInitialized()'));
      expect(
        configure.indexOf('ensureHandlersInitialized()'),
        lessThan(configure.indexOf('MethodChannel(')),
        reason: 'handlers must exist before channels bind to them',
      );
      expect(configure, contains('QrScannerChannel.PREVIEW_VIEW_TYPE'));
    });

    test('Android decodes on device with CameraX and ZXing, never ML Kit', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      final scanner = File(
        'android/app/src/main/kotlin/dev/caskade/caskade_app/QrScannerChannel.kt',
      ).readAsStringSync();

      for (final artefact in [
        'androidx.camera:camera-core:',
        'androidx.camera:camera-camera2:',
        'androidx.camera:camera-lifecycle:',
        'androidx.camera:camera-view:',
        'com.google.zxing:core:',
      ]) {
        expect(gradle, contains(artefact));
      }
      for (final banned in [
        'mlkit',
        'play-services',
        'com.google.android.gms',
      ]) {
        expect(gradle, isNot(contains(banned)), reason: banned);
        expect(scanner, isNot(contains(banned)), reason: banned);
      }
      expect(scanner, contains('PreviewView'));
      expect(scanner, contains('ImageAnalysis'));
      expect(
        scanner,
        isNot(contains('Log.')),
        reason: 'payloads stay unlogged',
      );
    });

    test('iOS exposes the capture session through a preview platform view', () {
      final swift = File(
        'ios/Runner/QrScannerChannel.swift',
      ).readAsStringSync();
      expect(swift, contains('dev.caskade.app/qr_scanner_preview'));
      expect(swift, contains('FlutterPlatformViewFactory'));
      expect(swift, contains('AVCaptureVideoPreviewLayer'));
      expect(swift, contains('registrar.register('));
      for (final logger in ['print(', 'NSLog(', 'os_log(']) {
        expect(
          swift,
          isNot(contains(logger)),
          reason: 'payloads stay unlogged',
        );
      }
    });
  });
}

/// Returns the body of the first Kotlin `fun <name>(` in [source], braces
/// matched.
String _kotlinFunctionBody(String source, String name) {
  final start = source.indexOf(RegExp('fun $name\\('));
  expect(start, isNonNegative, reason: 'fun $name not found');
  final open = source.indexOf('{', start);
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    final char = source[i];
    if (char == '{') depth++;
    if (char == '}') {
      depth--;
      if (depth == 0) return source.substring(open, i + 1);
    }
  }
  fail('Unbalanced braces in fun $name');
}
