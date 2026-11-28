import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android release signing fails closed and pins upload cert SHA-256', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final prepare = _jobBlock(workflow, 'prepare');
    final buildAndroid = _jobBlock(workflow, 'build-android');
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final verifier = File(
      'scripts/verify-android-signing.sh',
    ).readAsStringSync();
    final gitignore = File('.gitignore').readAsStringSync();

    for (final secret in [
      'ANDROID_KEYSTORE_B64',
      'ANDROID_KEYSTORE_PASSWORD',
      'ANDROID_KEY_ALIAS',
      'ANDROID_KEY_PASSWORD',
      'ANDROID_SIGNING_CERT_SHA256',
    ]) {
      expect(prepare, contains(secret), reason: secret);
    }

    expect(buildAndroid, contains('ANDROID_REQUIRE_RELEASE_SIGNING: "true"'));
    expect(
      buildAndroid,
      contains(
        './scripts/verify-android-signing.sh build/app/outputs/flutter-apk/app-release.apk',
      ),
    );
    expect(
      buildAndroid,
      contains(
        './scripts/verify-android-signing.sh build/app/outputs/bundle/release/app-release.aab',
      ),
    );
    expect(buildAndroid, contains('secrets.ANDROID_SIGNING_CERT_SHA256'));

    expect(gradle, contains('ANDROID_REQUIRE_RELEASE_SIGNING'));
    expect(
      gradle,
      contains('if (requireReleaseSigning && !hasReleaseKeystore)'),
    );
    expect(gradle, contains('throw GradleException'));
    expect(
      gradle,
      contains('signingConfigs.getByName("debug")'),
      reason: 'secret-less local release builds retain the debug fallback',
    );

    expect(verifier, contains('verify --verbose --print-certs'));
    expect(verifier, contains('2>&1'));
    expect(verifier, contains('jarsigner -verify'));
    expect(verifier, contains('ANDROID_SIGNING_CERT_SHA256'));

    for (final pattern in [
      '/android/key.properties',
      '*.jks',
      '*.keystore',
      '*.p12',
      '*.p8',
      '*.mobileprovision',
    ]) {
      expect(gitignore, contains(pattern), reason: pattern);
    }
  });

  test('iOS release job verifies IPA code signature and TeamIdentifier', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final buildIos = _jobBlock(workflow, 'build-ios');

    expect(buildIos, contains('embedded.mobileprovision'));
    expect(buildIos, contains('codesign --verify --deep --strict'));
    expect(buildIos, contains(r'test "$TEAM" = "$IOS_TEAM_ID"'));
  });

  test('signing bash scripts pass bash -n syntax validation', () async {
    if (Platform.isWindows) return;

    for (final script in [
      'scripts/bootstrap-signing.sh',
      'scripts/verify-android-signing.sh',
    ]) {
      final result = await Process.run('bash', ['-n', script]);
      expect(
        result.exitCode,
        0,
        reason: '$script syntax error: ${result.stderr}',
      );
    }
  });

  test(
    'verify-android-signing.sh accepts stderr digest and rejects mismatches',
    () async {
      if (Platform.isWindows) return;

      const fingerprint =
          'cc51f0c672c2f1a1a82bf354ff585dbdbde1fe45ecc38d1754ea23925c4519be';
      const wrongFingerprint =
          '0000000000000000000000000000000000000000000000000000000000000000';
      final temp = await Directory.systemTemp.createTemp('caskade-apksigner-');
      addTearDown(() => temp.delete(recursive: true));

      final artifact = File('${temp.path}/signed.apk')
        ..writeAsStringSync('test');
      final signer = File('${temp.path}/apksigner')
        ..writeAsStringSync('''#!/usr/bin/env bash
cat >&2 <<'OUTPUT'
Verifies
Number of signers: 1
Signer #1 certificate SHA-256 digest: CC:51:F0:C6:72:C2:F1:A1:A8:2B:F3:54:FF:58:5D:BD:BD:E1:FE:45:EC:C3:8D:17:54:EA:23:92:5C:45:19:BE
OUTPUT
''');
      await Process.run('chmod', ['+x', signer.path]);

      final ok = await Process.run(
        'bash',
        ['scripts/verify-android-signing.sh', artifact.path],
        environment: {
          ...Platform.environment,
          'APKSIGNER': signer.path,
          'ANDROID_SIGNING_CERT_SHA256': fingerprint,
        },
      );
      expect(ok.exitCode, 0, reason: '${ok.stdout}\n${ok.stderr}');
      expect(ok.stdout, contains('Verified Android signature'));

      final mismatch = await Process.run(
        'bash',
        ['scripts/verify-android-signing.sh', artifact.path],
        environment: {
          ...Platform.environment,
          'APKSIGNER': signer.path,
          'ANDROID_SIGNING_CERT_SHA256': wrongFingerprint,
        },
      );
      expect(mismatch.exitCode, isNot(0));
      expect(
        mismatch.stderr,
        contains('does not match ANDROID_SIGNING_CERT_SHA256'),
      );

      final invalid = await Process.run(
        'bash',
        ['scripts/verify-android-signing.sh', artifact.path],
        environment: {
          ...Platform.environment,
          'APKSIGNER': signer.path,
          'ANDROID_SIGNING_CERT_SHA256': 'not-a-sha256',
        },
      );
      expect(invalid.exitCode, isNot(0));
      expect(invalid.stderr, contains('64 hex characters'));
    },
  );
}

String _jobBlock(String workflow, String name) {
  final start = workflow.indexOf('\n  $name:');
  expect(start, isNonNegative, reason: 'missing $name job');
  final next = workflow.indexOf(RegExp(r'\n  [a-z][a-z0-9-]*:'), start + 1);
  return workflow.substring(start, next < 0 ? workflow.length : next);
}
