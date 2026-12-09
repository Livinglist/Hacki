import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(L10n.reset);
  tearDown(L10n.reset);

  testWidgets('refreshes nested const translations without subscriptions', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(
      const Locale('en'),
    );
    addTearDown(locale.dispose);
    await tester.pumpWidget(_app(locale, const _ConstLabels()));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    locale.value = const Locale('fr');
    await tester.pumpAndSettle();
    expect(find.text('Langue'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retains state, edited text and scroll position', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(
      const Locale('en'),
    );
    addTearDown(locale.dispose);
    await tester.pumpWidget(_app(locale, const _Editor()));
    await tester.pumpAndSettle();
    final _EditorState original = tester.state<_EditorState>(
      find.byType(_Editor),
    );
    await tester.enterText(find.byType(TextField), 'Keep this draft');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    original.scroll.jumpTo(120);
    await tester.pumpAndSettle();

    locale.value = const Locale('fr');
    await tester.pumpAndSettle();

    expect(tester.state<_EditorState>(find.byType(_Editor)), same(original));
    expect(original.text.text, 'Keep this draft');
    expect(original.scroll.offset, 120);
    expect(find.text('Langue'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'same-locale parent updates do not invalidate const descendants',
    (WidgetTester tester) async {
      final ValueNotifier<int> revision = ValueNotifier<int>(0);
      addTearDown(revision.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: L10n.supportedLocales,
          localeListResolutionCallback: L10n.localeListResolutionCallback,
          localizationsDelegates: L10n.localizationsDelegates,
          builder: (BuildContext context, Widget? child) =>
              ValueListenableBuilder<int>(
                valueListenable: revision,
                child: child,
                builder: (BuildContext context, int value, Widget? child) =>
                    LocaleListener(child: child!),
              ),
          home: const Scaffold(body: _CountingLabel()),
        ),
      );
      await tester.pumpAndSettle();
      final _CountingLabelState label = tester.state<_CountingLabelState>(
        find.byType(_CountingLabel),
      );
      final int builds = label.builds;

      revision.value++;
      await tester.pumpAndSettle();
      expect(label.builds, builds);
      expect(
        tester.state<_CountingLabelState>(find.byType(_CountingLabel)),
        same(label),
      );
    },
  );

  testWidgets('coalesces rapid locale updates into the latest translation', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(
      const Locale('en'),
    );
    addTearDown(locale.dispose);
    await tester.pumpWidget(_app(locale, const _CountingLabel()));
    await tester.pumpAndSettle();
    final _CountingLabelState label = tester.state<_CountingLabelState>(
      find.byType(_CountingLabel),
    );
    final int builds = label.builds;

    locale
      ..value = const Locale('fr')
      ..value = const Locale('ja');
    await tester.pumpAndSettle();
    expect(find.text('言語'), findsOneWidget);
    expect(label.builds, builds + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('follows system changes without a widget-level dependency', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(null);
    addTearDown(locale.dispose);
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('es', 'MX'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(_app(locale, const _ConstLabels()));
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('言語'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('can dispose after a queued locale refresh', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(
      const Locale('en'),
    );
    addTearDown(locale.dispose);
    await tester.pumpWidget(_app(locale, const _ConstLabels()));
    await tester.pumpAndSettle();
    locale.value = const Locale('fr');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Widget _app(ValueNotifier<Locale?> locale, Widget child) =>
    ValueListenableBuilder<Locale?>(
      valueListenable: locale,
      builder: (BuildContext context, Locale? value, Widget? _) => MaterialApp(
        locale: value,
        supportedLocales: L10n.supportedLocales,
        localeListResolutionCallback: L10n.localeListResolutionCallback,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (BuildContext context, Widget? child) =>
            LocaleListener(child: child!),
        home: Scaffold(body: child),
      ),
    );

class _ConstLabels extends StatelessWidget {
  const _ConstLabels();

  @override
  Widget build(BuildContext context) =>
      const Column(children: <Widget>[_LanguageLabel(), _CancelLabel()]);
}

class _LanguageLabel extends StatelessWidget {
  const _LanguageLabel();

  @override
  Widget build(BuildContext context) => Text('Language'.i18n);
}

class _CancelLabel extends StatelessWidget {
  const _CancelLabel();

  @override
  Widget build(BuildContext context) => Text('Cancel'.i18n);
}

class _Editor extends StatefulWidget {
  const _Editor();

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final TextEditingController text = TextEditingController();
  final ScrollController scroll = ScrollController();

  @override
  void dispose() {
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: scroll,
    child: Column(
      children: <Widget>[
        const _LanguageLabel(),
        TextField(controller: text),
        for (int i = 0; i < 50; i++)
          SizedBox(height: 30, child: Text('Row $i')),
      ],
    ),
  );
}

class _CountingLabel extends StatefulWidget {
  const _CountingLabel();

  @override
  State<_CountingLabel> createState() => _CountingLabelState();
}

class _CountingLabelState extends State<_CountingLabel> {
  int builds = 0;

  @override
  Widget build(BuildContext context) {
    builds++;
    return Text('Language'.i18n);
  }
}
