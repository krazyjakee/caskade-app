import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

class _PngInfo {
  const _PngInfo({
    required this.width,
    required this.height,
    required this.bitDepth,
    required this.colorType,
    required this.hasTransparencyChunk,
  });

  final int width;
  final int height;
  final int bitDepth;
  final int colorType;
  final bool hasTransparencyChunk;

  /// PNG colour types with an alpha channel are 4 (greyscale+alpha) and 6 (RGBA).
  bool get isOpaque =>
      colorType != 4 && colorType != 6 && !hasTransparencyChunk;
}

_PngInfo _readPngInfo(File file) {
  expect(file.existsSync(), isTrue, reason: 'Missing PNG: ${file.path}');
  final bytes = file.readAsBytesSync();
  expect(
    bytes.length,
    greaterThanOrEqualTo(33),
    reason: 'PNG too small: ${file.path}',
  );

  // Standard 8-byte PNG signature.
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < signature.length; i++) {
    expect(
      bytes[i],
      signature[i],
      reason: 'Invalid PNG signature in ${file.path}',
    );
  }

  final data = ByteData.sublistView(bytes);
  final ihdrLength = data.getUint32(8, Endian.big);
  expect(ihdrLength, 13, reason: 'Invalid IHDR length in ${file.path}');
  final ihdrType = ascii.decode(bytes.sublist(12, 16));
  expect(ihdrType, 'IHDR', reason: 'First chunk must be IHDR in ${file.path}');

  final width = data.getUint32(16, Endian.big);
  final height = data.getUint32(20, Endian.big);
  final bitDepth = bytes[24];
  final colorType = bytes[25];

  var hasTrns = false;
  var hasIdat = false;
  var hasIend = false;
  var offset = 8;
  while (offset + 12 <= bytes.length) {
    final length = data.getUint32(offset, Endian.big);
    final chunkType = ascii.decode(bytes.sublist(offset + 4, offset + 8));
    if (chunkType == 'tRNS') hasTrns = true;
    if (chunkType == 'IDAT') hasIdat = true;
    if (chunkType == 'IEND') {
      hasIend = true;
      break;
    }
    offset += 12 + length;
  }

  expect(hasIdat, isTrue, reason: 'Missing IDAT chunk in ${file.path}');
  expect(hasIend, isTrue, reason: 'Missing IEND chunk in ${file.path}');

  return _PngInfo(
    width: width,
    height: height,
    bitDepth: bitDepth,
    colorType: colorType,
    hasTransparencyChunk: hasTrns,
  );
}

void _expectNexusStoryboardColor(String xml, String filePath) {
  expect(
    xml.contains('red="1" green="1" blue="1"'),
    isFalse,
    reason: '$filePath must not use a white sRGB background',
  );
  expect(
    xml.contains('white="1"'),
    isFalse,
    reason: '$filePath must not use a calibrated white background',
  );

  final match = RegExp(
    r'<color\s+key="backgroundColor"\s+red="([0-9.]+)"\s+green="([0-9.]+)"\s+blue="([0-9.]+)"\s+alpha="1"',
  ).firstMatch(xml);
  expect(
    match,
    isNotNull,
    reason: '$filePath must declare an opaque sRGB backgroundColor',
  );

  final r = double.parse(match!.group(1)!);
  final g = double.parse(match.group(2)!);
  final b = double.parse(match.group(3)!);

  expect(r, closeTo(6 / 255, 0.002), reason: '$filePath red channel != #06');
  expect(g, closeTo(9 / 255, 0.002), reason: '$filePath green channel != #09');
  expect(b, closeTo(20 / 255, 0.002), reason: '$filePath blue channel != #14');
}

void main() {
  final nexusHex =
      '#${(CaskadeTokens.surfaceBase.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  group('iOS branding assets', () {
    test('AppIcon.appiconset contains all expected opaque PNG sizes', () {
      const appIconDir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      final contentsFile = File('$appIconDir/Contents.json');
      expect(contentsFile.existsSync(), isTrue);

      final parsed =
          jsonDecode(contentsFile.readAsStringSync()) as Map<String, Object?>;
      final images = (parsed['images']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(images, isNotEmpty);

      var checkedAppStoreIcon = false;
      for (final entry in images) {
        final filename = entry['filename'] as String?;
        final sizeSpec = entry['size'] as String?;
        final scaleSpec = entry['scale'] as String?;
        expect(filename, isNotNull);
        expect(sizeSpec, isNotNull);
        expect(scaleSpec, isNotNull);

        final dims = sizeSpec!.split('x').map(double.parse).toList();
        final scale = int.parse(scaleSpec!.replaceAll('x', ''));
        final expectedWidth = (dims[0] * scale).round();
        final expectedHeight = (dims[1] * scale).round();

        final info = _readPngInfo(File('$appIconDir/$filename'));
        expect(info.width, expectedWidth, reason: '$filename width mismatch');
        expect(
          info.height,
          expectedHeight,
          reason: '$filename height mismatch',
        );
        expect(
          info.isOpaque,
          isTrue,
          reason: '$filename must be opaque (no alpha channel)',
        );
        if (expectedWidth == 1024 && expectedHeight == 1024) {
          checkedAppStoreIcon = true;
          expect(
            info.colorType,
            2,
            reason: '1024x1024 App Store icon must be 24-bit RGB',
          );
        }
      }

      expect(
        checkedAppStoreIcon,
        isTrue,
        reason: 'Missing 1024x1024 App Store icon entry',
      );
    });

    test('LaunchImage.imageset provides branded 1x/2x/3x assets', () {
      const launchDir = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
      final expected = <String, int>{
        'LaunchImage.png': 144,
        'LaunchImage@2x.png': 288,
        'LaunchImage@3x.png': 432,
      };
      for (final entry in expected.entries) {
        final info = _readPngInfo(File('$launchDir/${entry.key}'));
        expect(info.width, entry.value, reason: '${entry.key} width mismatch');
        expect(
          info.height,
          entry.value,
          reason: '${entry.key} height mismatch',
        );
      }
    });

    test('LaunchScreen and Main storyboards use Nexus #060914 background', () {
      final launchStoryboard = File(
        'ios/Runner/Base.lproj/LaunchScreen.storyboard',
      ).readAsStringSync();
      _expectNexusStoryboardColor(
        launchStoryboard,
        'ios/Runner/Base.lproj/LaunchScreen.storyboard',
      );
      expect(launchStoryboard, contains('image="LaunchImage"'));
      expect(launchStoryboard, contains('firstAttribute="centerX"'));
      expect(launchStoryboard, contains('firstAttribute="centerY"'));

      final mainStoryboard = File(
        'ios/Runner/Base.lproj/Main.storyboard',
      ).readAsStringSync();
      _expectNexusStoryboardColor(
        mainStoryboard,
        'ios/Runner/Base.lproj/Main.storyboard',
      );

      final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(infoPlist, contains('<string>LaunchScreen</string>'));
      expect(
        infoPlist,
        contains('<string>UIStatusBarStyleLightContent</string>'),
      );
    });
  });

  group('Android branding assets', () {
    const densities = <String, ({int legacy, int adaptive, int splash})>{
      'mipmap-mdpi': (legacy: 48, adaptive: 108, splash: 144),
      'mipmap-hdpi': (legacy: 72, adaptive: 162, splash: 216),
      'mipmap-xhdpi': (legacy: 96, adaptive: 216, splash: 288),
      'mipmap-xxhdpi': (legacy: 144, adaptive: 324, splash: 432),
      'mipmap-xxxhdpi': (legacy: 192, adaptive: 432, splash: 576),
    };

    test('legacy, adaptive, and splash mipmap PNGs match expected sizes', () {
      const resRoot = 'android/app/src/main/res';
      for (final entry in densities.entries) {
        final dir = '$resRoot/${entry.key}';
        final spec = entry.value;

        final legacy = _readPngInfo(File('$dir/ic_launcher.png'));
        expect(legacy.width, spec.legacy);
        expect(legacy.height, spec.legacy);

        final foreground = _readPngInfo(
          File('$dir/ic_launcher_foreground.png'),
        );
        expect(foreground.width, spec.adaptive);
        expect(foreground.height, spec.adaptive);
        expect(foreground.colorType, 6);

        final monochrome = _readPngInfo(
          File('$dir/ic_launcher_monochrome.png'),
        );
        expect(monochrome.width, spec.adaptive);
        expect(monochrome.height, spec.adaptive);
        expect(monochrome.colorType, 6);

        final splash = _readPngInfo(File('$dir/launch_image.png'));
        expect(splash.width, spec.splash);
        expect(splash.height, spec.splash);
        expect(splash.colorType, 6);
      }
    });

    test('adaptive icon XML configures Nexus background and layers', () {
      final adaptiveXml = File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
      ).readAsStringSync();
      expect(adaptiveXml, contains('<adaptive-icon'));
      expect(
        adaptiveXml,
        contains('android:drawable="@drawable/ic_launcher_background"'),
      );
      expect(
        adaptiveXml,
        contains('android:drawable="@mipmap/ic_launcher_foreground"'),
      );
      expect(
        adaptiveXml,
        contains('android:drawable="@mipmap/ic_launcher_monochrome"'),
      );

      final bgXml = File(
        'android/app/src/main/res/drawable/ic_launcher_background.xml',
      ).readAsStringSync();
      expect(bgXml, contains('@color/nexus_base'));
    });

    test('colors, launch drawables, and themes use Nexus #060914', () {
      expect(nexusHex, '#060914');

      final colorsXml = File(
        'android/app/src/main/res/values/colors.xml',
      ).readAsStringSync();
      expect(
        colorsXml.toLowerCase(),
        contains('<color name="nexus_base">$nexusHex</color>'),
      );

      for (final path in [
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
      ]) {
        final xml = File(path).readAsStringSync();
        expect(xml, contains('@color/nexus_base'), reason: path);
        expect(xml, contains('@mipmap/launch_image'), reason: path);
        expect(xml, isNot(contains('@android:color/white')), reason: path);
        expect(xml, isNot(contains('?android:colorBackground')), reason: path);
      }

      for (final path in [
        'android/app/src/main/res/values/styles.xml',
        'android/app/src/main/res/values-night/styles.xml',
      ]) {
        final xml = File(path).readAsStringSync();
        expect(xml, isNot(contains('Theme.Light')), reason: path);
        expect(xml, contains('@drawable/launch_background'), reason: path);
        expect(xml, contains('@color/nexus_base'), reason: path);
        expect(xml, isNot(contains('?android:colorBackground')), reason: path);
      }

      for (final path in [
        'android/app/src/main/res/values-v31/styles.xml',
        'android/app/src/main/res/values-night-v31/styles.xml',
      ]) {
        final xml = File(path).readAsStringSync();
        expect(xml, isNot(contains('Theme.Light')), reason: path);
        expect(
          xml,
          contains(
            '<item name="android:windowSplashScreenBackground">@color/nexus_base</item>',
          ),
          reason: path,
        );
        expect(
          xml,
          contains(
            '<item name="android:windowSplashScreenAnimatedIcon">@mipmap/ic_launcher_foreground</item>',
          ),
          reason: path,
        );
        expect(
          xml,
          contains(
            '<item name="android:windowBackground">@color/nexus_base</item>',
          ),
          reason: path,
        );
      }
    });
  });
}
