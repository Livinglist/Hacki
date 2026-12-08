import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    L10n.reset();
    L10n.languageCode = 'en';
  });
  tearDown(L10n.reset);

  test('String.i18n translates a stored key using the current language', () {
    const String key = 'settingsLanguage';

    expect(key.i18n, 'Language');
    L10n.languageCode = 'es';
    expect(key.i18n, 'Idioma');
    L10n.languageCode = 'ja';
    expect(key.i18n, '言語');
    L10n.languageCode = 'en';
    expect(key.i18n, 'Language');
  });

  test('unknown and empty keys return their original value safely', () {
    for (final String language in L10n.languageNames.keys) {
      L10n.languageCode = language;
      expect('missing.translation.key'.i18n, 'missing.translation.key');
      expect(''.i18n, '');
    }
  });

  final Map<String, dynamic> english = _catalog('en');
  final Iterable<String> plainKeys = english.keys.where((String key) {
    if (key.startsWith('@')) return false;
    final Map<String, dynamic>? metadata =
        english['@$key'] as Map<String, dynamic>?;
    final Map<String, dynamic>? placeholders =
        metadata?['placeholders'] as Map<String, dynamic>?;
    return placeholders == null || placeholders.isEmpty;
  });

  for (final String language in L10n.languageNames.keys) {
    test('String.i18n resolves every plain message in $language', () {
      L10n.languageCode = language;
      final Map<String, dynamic> translations = _catalog(language);

      for (final String key in plainKeys) {
        expect(key.i18n, translations[key], reason: '$language:$key');
      }
    });
  }

  testWidgets('locale changes preserve the route, draft and open dialog', (
    WidgetTester tester,
  ) async {
    L10n.languageCode = '';
    final ValueNotifier<Locale> locale = ValueNotifier<Locale>(
      const Locale('en'),
    );
    addTearDown(locale.dispose);

    await tester.pumpWidget(
      ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (BuildContext context, Locale value, Widget? child) {
          return MaterialApp(
            locale: value,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            routes: <String, WidgetBuilder>{
              '/': (BuildContext context) => Scaffold(
                body: TextButton(
                  key: const ValueKey<String>('open-details'),
                  onPressed: () => Navigator.of(context).pushNamed('/details'),
                  child: const Text('Details'),
                ),
              ),
              '/details': (BuildContext context) => const _LanguageDetailPage(),
            },
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('open-details')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Keep this draft');
    await tester.tap(find.byKey(const ValueKey<String>('open-dialog')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('dialog-title')))
          .data,
      'Language',
    );

    locale.value = const Locale('fr');
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('dialog-title')))
          .data,
      'Langue',
    );
    expect('settingsLanguage'.i18n, 'Langue');
    await tester.tap(find.byKey(const ValueKey<String>('close-dialog')));
    await tester.pumpAndSettle();

    expect(find.byType(_LanguageDetailPage), findsOneWidget);
    expect(find.text('Langue'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Keep this draft',
    );
    expect(
      ModalRoute.of(
        tester.element(find.byType(_LanguageDetailPage)),
      )!.settings.name,
      '/details',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('String.i18n follows the active system locale delegate', (
    WidgetTester tester,
  ) async {
    L10n.languageCode = '';
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('es', 'MX'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        home: const Scaffold(body: _LanguageLabel()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    expect('settingsLanguage'.i18n, 'Idioma');

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('言語'), findsOneWidget);
    expect('settingsLanguage'.i18n, '言語');
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching to System keeps a matching effective locale', (
    WidgetTester tester,
  ) async {
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('es', 'MX'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final ValueNotifier<String> language = ValueNotifier<String>('es');
    addTearDown(language.dispose);

    await tester.pumpWidget(
      ValueListenableBuilder<String>(
        valueListenable: language,
        builder: (BuildContext context, String value, Widget? child) {
          L10n.languageCode = value;
          return MaterialApp(
            locale: L10n.localeForLanguageCode(value),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            home: const Scaffold(body: _LanguageLabel()),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    expect('settingsLanguage'.i18n, 'Idioma');

    language.value = '';
    await tester.pumpAndSettle();

    expect(L10n.languageCode, isEmpty);
    expect(
      Localizations.localeOf(tester.element(find.byType(_LanguageLabel))),
      const Locale('es'),
    );
    expect(find.text('Idioma'), findsOneWidget);
    expect('settingsLanguage'.i18n, 'Idioma');
    expect(tester.takeException(), isNull);
  });
}

Map<String, dynamic> _catalog(String language) =>
    jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync())
        as Map<String, dynamic>;

class _LanguageLabel extends StatelessWidget {
  const _LanguageLabel();

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Text('settingsLanguage'.i18n);
  }
}

class _LanguageDetailPage extends StatefulWidget {
  const _LanguageDetailPage();

  @override
  State<_LanguageDetailPage> createState() => _LanguageDetailPageState();
}

class _LanguageDetailPageState extends State<_LanguageDetailPage> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          const _LanguageLabel(),
          TextField(controller: _controller),
          TextButton(
            key: const ValueKey<String>('open-dialog'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (BuildContext context) {
                L10n.watch(context);
                return AlertDialog(
                  title: Text(
                    'settingsLanguage'.i18n,
                    key: const ValueKey<String>('dialog-title'),
                  ),
                  actions: <Widget>[
                    TextButton(
                      key: const ValueKey<String>('close-dialog'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('settingsCancel'.i18n),
                    ),
                  ],
                );
              },
            ),
            child: const Text('Open dialog'),
          ),
        ],
      ),
    );
  }
}
