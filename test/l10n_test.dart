import 'dart:convert';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/state/appearance_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/identity_recovery_dialog.dart';
import 'package:caskade_app/widgets/stop_game_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ARB localization integrity & copy guidelines', () {
    test(
      'app_en.arb and app_sv.arb have 100% key parity, translator notes, placeholder parity, and British English',
      () {
        final enRaw = File('lib/l10n/app_en.arb').readAsStringSync();
        final svRaw = File('lib/l10n/app_sv.arb').readAsStringSync();
        final enMap = jsonDecode(enRaw) as Map<String, Object?>;
        final svMap = jsonDecode(svRaw) as Map<String, Object?>;

        expect(enMap['@@locale'], 'en');
        expect(svMap['@@locale'], 'sv');

        final enKeys = enMap.keys.where((k) => !k.startsWith('@')).toSet();
        final svKeys = svMap.keys.where((k) => !k.startsWith('@')).toSet();

        expect(enKeys, isNotEmpty);
        expect(
          enKeys.difference(svKeys),
          isEmpty,
          reason: 'Every English key must be translated in app_sv.arb',
        );
        expect(
          svKeys.difference(enKeys),
          isEmpty,
          reason:
              'app_sv.arb must not contain orphan keys absent from app_en.arb',
        );

        final usSpellingPatterns = <RegExp>[
          RegExp(r'\bfavorit(?:e|es|ed|ing)\b', caseSensitive: false),
          RegExp(r'\bcolor(?:s|ed|ing|ful)?\b', caseSensitive: false),
          RegExp(r'\blicense(?:s|d)?\b', caseSensitive: false),
          RegExp(r'\bcenter(?:s|ed|ing)?\b', caseSensitive: false),
          RegExp(r'\bcustomiz(?:e|es|ed|ing|ation)\b', caseSensitive: false),
          RegExp(r'\bserializ(?:e|es|ed|ing|ation)\b', caseSensitive: false),
        ];

        for (final key in enKeys) {
          final enValue = enMap[key];
          final svValue = svMap[key];
          expect(
            enValue,
            isA<String>().having((s) => s.trim(), 'trimmed', isNotEmpty),
            reason: 'app_en.arb:$key must be a non-empty string',
          );
          expect(
            svValue,
            isA<String>().having((s) => s.trim(), 'trimmed', isNotEmpty),
            reason: 'app_sv.arb:$key must be a non-empty string',
          );

          final meta = enMap['@$key'];
          expect(
            meta,
            isA<Map<String, Object?>>(),
            reason: 'app_en.arb must declare @$key metadata',
          );
          final metaMap = meta! as Map<String, Object?>;
          expect(
            metaMap['description'],
            isA<String>().having((s) => s.trim(), 'trimmed', isNotEmpty),
            reason:
                'app_en.arb:@$key must have a non-empty translator description',
          );

          final enStr = enValue! as String;
          final svStr = svValue! as String;

          final enPlaceholders = _extractIcuPlaceholders(enStr);
          final svPlaceholders = _extractIcuPlaceholders(svStr);
          expect(
            svPlaceholders,
            equals(enPlaceholders),
            reason: 'Placeholder mismatch for key "$key"',
          );

          if (enPlaceholders.isNotEmpty) {
            final declared = (metaMap['placeholders'] as Map<String, Object?>?)
                ?.keys
                .toSet();
            expect(
              declared,
              equals(enPlaceholders),
              reason: 'Declared placeholders in @$key must match message',
            );
          }

          if (!enStr.contains('caskade://')) {
            for (final pattern in usSpellingPatterns) {
              expect(
                pattern.hasMatch(enStr),
                isFalse,
                reason:
                    'app_en.arb:$key contains US spelling matching ${pattern.pattern}: "$enStr"',
              );
            }
          }
        }
      },
    );
  });

  group('AppearanceController locale persistence', () {
    test(
      'serialises locale override and falls back safely for unknown codes',
      () {
        final persisted = <AppearanceSettings>[];
        final controller = AppearanceController(onPersist: persisted.add);
        addTearDown(controller.dispose);

        expect(controller.locale, isNull);

        controller.setLocale(const Locale('sv'));
        expect(controller.locale, const Locale('sv'));
        expect(persisted, hasLength(1));

        final restoredSv = AppearanceSettings.fromJson(
          controller.settings.toJson(),
        );
        expect(restoredSv.locale, const Locale('sv'));
        expect(restoredSv, equals(controller.settings));

        controller.setLocale(const Locale('en'));
        expect(controller.locale, const Locale('en'));
        expect(
          AppearanceSettings.fromJson(controller.settings.toJson()).locale,
          const Locale('en'),
        );

        controller.setLocale(null);
        expect(controller.locale, isNull);
        expect(
          AppearanceSettings.fromJson(controller.settings.toJson()).locale,
          isNull,
        );

        final unknownRestored = AppearanceSettings.fromJson(
          const <String, Object?>{'locale': 'xx'},
        );
        expect(unknownRestored.locale, isNull);
      },
    );
  });

  group('Swedish device locale rendering across every screen', () {
    testWidgets(
      'switching device locale to sv renders Swedish on Home, Library, Game Detail, Remote, Keyboard, Devices, Appearance, and About',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        tester.platformDispatcher.localeTestValue = const Locale('sv');
        tester.platformDispatcher.localesTestValue = const <Locale>[
          Locale('sv'),
        ];
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);

        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        // Home screen in Swedish
        expect(find.text('SPELAR NU'), findsOneWidget);
        expect(find.text('Styr på TV'), findsOneWidget);
        expect(find.text('Stoppa…'), findsOneWidget);
        expect(find.text('Instanskontroller'), findsOneWidget);
        expect(find.text('Konsolläge'), findsOneWidget);
        expect(find.text('Synka nu'), findsOneWidget);
        expect(find.text('Öppna fjärrkontroll'), findsOneWidget);
        expect(find.text('Hem'), findsOneWidget);
        expect(find.text('Bibliotek'), findsOneWidget);
        expect(find.text('Fjärrkontroll'), findsOneWidget);
        expect(find.text('Enheter'), findsOneWidget);

        // Library screen in Swedish
        await tester.tap(find.text('Bibliotek'));
        await tester.pumpAndSettle();
        expect(find.text('Alla spel'), findsOneWidget);
        expect(find.text('Installerade'), findsOneWidget);
        expect(find.text('Nyligen spelade'), findsOneWidget);
        expect(find.text('Körs nu'), findsOneWidget);
        final filterList = find
            .ancestor(
              of: find.text('Alla spel'),
              matching: find.byType(ListView),
            )
            .first;
        await tester.drag(filterList, const Offset(-400, 0));
        await tester.pumpAndSettle();
        expect(find.text('Emulerade'), findsOneWidget);
        expect(find.text('Favoriter'), findsOneWidget);

        // Game Detail screen in Swedish
        await tester.tap(find.text('Hades II').first);
        await tester.pumpAndSettle();
        final detailScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.text('SPELTID'),
          200,
          scrollable: detailScrollable,
        );
        expect(find.text('SPELTID'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('SPARFILER & PRESTATIONER'),
          200,
          scrollable: detailScrollable,
        );
        expect(find.text('SPARFILER & PRESTATIONER'), findsOneWidget);
        expect(find.text('Skrivskyddad'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // Remote screen & Keyboard sheet in Swedish
        await tester.tap(find.text('Fjärrkontroll'));
        await tester.pumpAndSettle();
        expect(find.text('Sida upp'), findsOneWidget);
        expect(find.text('Sida ned'), findsOneWidget);
        expect(find.text('Välj'), findsOneWidget);
        expect(find.text('Tillbaka'), findsOneWidget);
        expect(find.text('Snabbtitt'), findsOneWidget);
        expect(find.text('Sök'), findsOneWidget);
        expect(find.text('Vy'), findsOneWidget);
        expect(find.text('Meny'), findsOneWidget);
        expect(find.text('Tangentbord…'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Navigera upp'));
        await tester.pumpAndSettle();
        expect(find.text('Upp → Living room TV'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Tangentbord…'),
          160,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Tangentbord…'));
        await tester.pumpAndSettle();
        expect(find.text('Tangentbord för Living room TV'), findsOneWidget);
        expect(find.text('Direktsökning'), findsOneWidget);
        expect(find.text('Rensa'), findsOneWidget);
        expect(find.text('Skicka'), findsOneWidget);
        await tester.tap(find.byTooltip('Stäng'));
        await tester.pumpAndSettle();

        // Devices screen in Swedish
        await tester.tap(find.text('Enheter'));
        await tester.pumpAndSettle();
        expect(find.text('Parkopplade enheter'), findsOneWidget);
        expect(find.text('Skanna QR-kod…'), findsOneWidget);
        expect(find.text('Parkoppla med länk…'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Om Caskade Companion'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('I närheten i ditt nätverk'), findsOneWidget);
        expect(find.text('Parkoppla…'), findsOneWidget);
        expect(find.text('Om & juridik'), findsOneWidget);

        // About screen in Swedish
        await tester.tap(find.text('Om Caskade Companion'));
        await tester.pumpAndSettle();
        expect(find.text('Om'), findsOneWidget);
        expect(find.text('Integritetspolicy'), findsOneWidget);
        expect(find.text('Läs hela integritetspolicyn…'), findsOneWidget);
        expect(find.text('Licens'), findsOneWidget);
        expect(find.text('Tredjepartslicenser'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // Appearance sheet in Swedish
        await tester.tap(find.byTooltip('Utseende…'));
        await tester.pumpAndSettle();
        expect(find.text('Utseende'), findsOneWidget);
        expect(find.text('Tema'), findsOneWidget);
        expect(find.text('Accentfärg'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Språk'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Språk'), findsOneWidget);
        expect(find.text('Systemstandard'), findsOneWidget);
        expect(find.text('English (UK)'), findsOneWidget);
        expect(find.text('Svenska'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Live in-app language switching without restart', () {
    testWidgets(
      'switching English -> Svenska -> English inside AppearanceSheet updates every screen immediately with zero overflows',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final appearanceController = AppearanceController();
        addTearDown(appearanceController.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            appearanceController: appearanceController,
          ),
        );
        await tester.pumpAndSettle();

        // Initially English
        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Remote'), findsOneWidget);
        expect(find.text('Devices'), findsOneWidget);

        // Open Appearance sheet and switch to Svenska
        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Svenska'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.widgetWithText(ChoiceChip, 'Svenska'));
        await tester.pumpAndSettle();

        // AppearanceSheet itself updates immediately to Swedish
        expect(appearanceController.locale, const Locale('sv'));
        expect(find.text('Utseende'), findsOneWidget);
        expect(find.text('Språk'), findsOneWidget);
        expect(find.text('Systemstandard'), findsOneWidget);

        // Close sheet and verify every tab is immediately Swedish
        await tester.tap(find.byTooltip('Stäng'));
        await tester.pumpAndSettle();
        expect(find.text('SPELAR NU'), findsOneWidget);
        expect(find.text('Bibliotek'), findsOneWidget);
        expect(find.text('Fjärrkontroll'), findsOneWidget);
        expect(find.text('Enheter'), findsOneWidget);

        for (final tab in <String>[
          'Bibliotek',
          'Fjärrkontroll',
          'Enheter',
          'Hem',
        ]) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        // Switch back to English (UK) inside Appearance sheet
        await tester.tap(find.byTooltip('Utseende…'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('English (UK)'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.widgetWithText(ChoiceChip, 'English (UK)'));
        await tester.pumpAndSettle();

        expect(appearanceController.locale, const Locale('en'));
        expect(find.text('Appearance'), findsOneWidget);
        expect(find.text('Language'), findsOneWidget);
        expect(find.text('System default'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Remote'), findsOneWidget);
        expect(find.text('Devices'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dialogs (StopGameDialog and IdentityRecoveryDialog) render localized Swedish copy',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('sv'),
            localizationsDelegates: caskadeLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        confirmStopGameDialog(
                          context,
                          gameTitle: 'Hades II',
                          instanceName: 'Living room TV',
                        );
                      },
                      child: const Text('Open stop'),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        showIdentityRecoveryDialog(context, isMissing: true);
                      },
                      child: const Text('Open recovery'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open stop'));
        await tester.pumpAndSettle();
        expect(find.text('Stoppa Hades II?'), findsOneWidget);
        expect(find.text('Fortsätt spela'), findsOneWidget);
        expect(find.text('Stoppa'), findsOneWidget);
        await tester.tap(find.text('Fortsätt spela'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open recovery'));
        await tester.pumpAndSettle();
        expect(find.text('Enhetsidentitet saknas'), findsOneWidget);
        expect(find.text('Omparkoppling krävs'), findsOneWidget);
        expect(find.text('Skapa ny identitet'), findsOneWidget);
        await tester.tap(find.text('Avbryt'));
        await tester.pumpAndSettle();
      },
    );
  });
}

Set<String> _extractIcuPlaceholders(String message) {
  final result = <String>{};
  _parseIcuSegment(message, 0, result, stopAtClose: false);
  return result;
}

int _parseIcuSegment(
  String message,
  int start,
  Set<String> result, {
  required bool stopAtClose,
}) {
  var i = start;
  while (i < message.length) {
    final ch = message[i];
    if (ch == '{') {
      i = _parseIcuArg(message, i + 1, result);
    } else if (ch == '}') {
      if (stopAtClose) return i + 1;
      i++;
    } else {
      i++;
    }
  }
  return i;
}

int _parseIcuArg(String message, int start, Set<String> result) {
  var i = start;
  while (i < message.length && message[i] == ' ') {
    i++;
  }
  final nameStart = i;
  while (i < message.length && message[i] != ',' && message[i] != '}') {
    i++;
  }
  final name = message.substring(nameStart, i).trim();
  if (name.isNotEmpty) {
    result.add(name);
  }
  if (i >= message.length) return i;
  if (message[i] == '}') return i + 1;
  i++; // skip comma
  while (i < message.length && message[i] == ' ') {
    i++;
  }
  final kindStart = i;
  while (i < message.length && message[i] != ',' && message[i] != '}') {
    i++;
  }
  final kind = message.substring(kindStart, i).trim();
  if (i >= message.length) return i;
  if (message[i] == '}') return i + 1;
  i++; // skip comma
  if (kind == 'plural' || kind == 'select') {
    while (i < message.length) {
      while (i < message.length && message[i] == ' ') {
        i++;
      }
      if (i >= message.length) return i;
      if (message[i] == '}') return i + 1;
      while (i < message.length &&
          message[i] != ' ' &&
          message[i] != '{' &&
          message[i] != '}') {
        i++;
      }
      while (i < message.length && message[i] == ' ') {
        i++;
      }
      if (i < message.length && message[i] == '{') {
        i = _parseIcuSegment(message, i + 1, result, stopAtClose: true);
      }
    }
    return i;
  }
  var depth = 1;
  while (i < message.length && depth > 0) {
    if (message[i] == '{') depth++;
    if (message[i] == '}') depth--;
    i++;
  }
  return i;
}
