import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/item_text.dart';
import 'package:hacki/services/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _FakeTranslationService implements TranslationService {
  _FakeTranslationService({
    this.available = true,
    this.result = 'Bonjour monde: https://example.com',
    this.failure,
    this.response,
  });

  final bool available;
  final String result;
  final Object? failure;
  final Future<String>? response;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) {
    if (failure != null) return Future<String>.error(failure!);
    return response ?? Future<String>.value(result);
  }
}

void main() {
  late _MockPreferenceCubit preferences;
  String? copiedText;
  String? lookupUrl;

  const MethodChannel launcher = MethodChannel(
    'plugins.flutter.io/url_launcher',
  );

  setUp(() {
    L10n.reset();
    preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    copiedText = null;
    lookupUrl = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copiedText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String;
        } else if (call.method == 'Clipboard.getData') {
          return <String, String?>{'text': copiedText};
        } else if (call.method == 'Clipboard.hasStrings') {
          return <String, bool>{'value': copiedText?.isNotEmpty ?? false};
        }
        return null;
      })
      ..setMockMethodCallHandler(launcher, (MethodCall call) async {
        if (call.method == 'canLaunch') {
          lookupUrl =
              (call.arguments as Map<dynamic, dynamic>)['url'] as String;
        }
        return false;
      });
  });

  tearDown(() async {
    await preferences.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(launcher, null);
    L10n.reset();
  });

  Future<TranslationCubit> pumpTranslation(
    WidgetTester tester, {
    String targetLanguage = 'fr',
    String source = 'Hi.',
    _FakeTranslationService? service,
    bool prepareTranslation = true,
    bool hidden = false,
  }) async {
    final TranslationCubit translation = TranslationCubit(
      service: service ?? _FakeTranslationService(),
    );
    await translation.initialize(targetLanguage: targetLanguage);
    final Comment comment = Comment.fromJson(<String, dynamic>{
      'id': 1,
      'text': source,
      'type': 'comment',
    });
    if (prepareTranslation) {
      await translation.translate(commentId: comment.id, source: comment.text);
    }
    if (hidden) translation.toggle();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<TranslationCubit>.value(value: translation),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ItemText(
              item: comment,
              textScaler: TextScaler.noScaling,
              selectable: true,
              translate: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await translation.close();
    });
    return translation;
  }

  Future<AdaptiveTextSelectionToolbar> selectionMenu(
    WidgetTester tester, {
    int? baseOffset,
    int extentOffset = 0,
  }) async {
    final EditableTextState editable = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    editable.widget.controller.selection = TextSelection(
      baseOffset: baseOffset ?? editable.widget.controller.text.length,
      extentOffset: extentOffset,
    );
    await tester.pump();
    final SelectableText selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    return selectable.contextMenuBuilder!(
          tester.element(find.byType(SelectableText)),
          editable,
        )
        as AdaptiveTextSelectionToolbar;
  }

  Future<Uri> lookup(
    WidgetTester tester,
    AdaptiveTextSelectionToolbar menu,
    String provider,
  ) async {
    lookupUrl = null;
    menu.buttonItems!
        .singleWhere(
          (ContextMenuButtonItem item) => item.label == provider.i18n,
        )
        .onPressed
        ?.call();
    await tester.pumpAndSettle();
    expect(lookupUrl, isNotNull);
    return Uri.parse(lookupUrl!);
  }

  testWidgets('reverse selection copies and looks up translated content', (
    WidgetTester tester,
  ) async {
    await pumpTranslation(tester);
    final AdaptiveTextSelectionToolbar menu = await selectionMenu(
      tester,
      baseOffset: 13,
      extentOffset: 8,
    );
    expect(
      (await lookup(tester, menu, 'Wikipedia')).toString(),
      'https://fr.wikipedia.org/wiki/monde',
    );
    expect(
      (await lookup(tester, menu, 'Wiktionary')).toString(),
      'https://fr.wiktionary.org/wiki/monde',
    );

    menu.buttonItems!
        .singleWhere(
          (ContextMenuButtonItem item) =>
              item.type == ContextMenuButtonType.copy,
        )
        .onPressed
        ?.call();
    await tester.pumpAndSettle();
    expect(copiedText, 'monde');
    expect(tester.takeException(), isNull);
  });

  for (final String mode in <String>[
    'hidden',
    'pending',
    'failed',
    'unavailable',
  ]) {
    testWidgets(
      'original $mode text uses English lookup despite target and UI',
      (WidgetTester tester) async {
        L10n.languageCode = 'ja';
        final Completer<String> response = Completer<String>();
        final TranslationCubit translation = await pumpTranslation(
          tester,
          source: 'Hello world',
          hidden: mode == 'hidden',
          prepareTranslation: mode != 'pending',
          service: _FakeTranslationService(
            available: mode != 'unavailable',
            failure: mode == 'failed'
                ? PlatformException(code: 'TRANSLATION_FAILED')
                : null,
            response: mode == 'pending' ? response.future : null,
          ),
        );
        Future<void>? pending;
        if (mode == 'pending') {
          pending = translation.translate(commentId: 1, source: 'Hello world');
          await tester.pumpAndSettle();
          expect(translation.state.pendingCount, 1);
        }
        final AdaptiveTextSelectionToolbar menu = await selectionMenu(tester);
        for (final String provider in <String>['Wikipedia', 'Wiktionary']) {
          final Uri uri = await lookup(tester, menu, provider);
          expect(uri.host, 'en.${provider.toLowerCase()}.org');
          expect(uri.pathSegments.last, 'Hello world');
        }
        if (pending != null) {
          response.complete('Bonjour monde');
          await pending;
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (String, String) language in <(String, String)>[
    ('pt-BR', 'pt'),
    ('pt_BR', 'pt'),
    ('zh-Hans', 'zh'),
    ('zh-Hant', 'zh'),
  ]) {
    testWidgets('displayed ${language.$1} uses ${language.$2} lookup domains', (
      WidgetTester tester,
    ) async {
      L10n.languageCode = 'de';
      await pumpTranslation(
        tester,
        targetLanguage: language.$1,
        service: _FakeTranslationService(result: 'Translated word'),
      );
      final AdaptiveTextSelectionToolbar menu = await selectionMenu(tester);
      for (final String provider in <String>['Wikipedia', 'Wiktionary']) {
        final Uri uri = await lookup(tester, menu, provider);
        expect(uri.host, '${language.$2}.${provider.toLowerCase()}.org');
        expect(uri.pathSegments.last, 'Translated word');
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final bool translated in <bool>[true, false]) {
    testWidgets(
      '${translated ? 'translated' : 'original'} lookup encodes selected title',
      (WidgetTester tester) async {
        const String selected = 'café/你好 🧪#?%';
        await pumpTranslation(
          tester,
          source: translated ? 'Original English' : selected,
          prepareTranslation: translated,
          service: _FakeTranslationService(result: selected),
        );
        final AdaptiveTextSelectionToolbar menu = await selectionMenu(tester);
        for (final String provider in <String>['Wikipedia', 'Wiktionary']) {
          final Uri uri = await lookup(tester, menu, provider);
          expect(uri.scheme, 'https');
          expect(
            uri.host,
            '${translated ? 'fr' : 'en'}.${provider.toLowerCase()}.org',
          );
          expect(uri.pathSegments, <String>['wiki', selected]);
          expect(uri.query, isEmpty);
          expect(uri.fragment, isEmpty);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('translated links and screen-reader text follow the display', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TranslationCubit translation = await pumpTranslation(tester);
    const String displayed = 'Bonjour monde: https://example.com';
    final SelectableText selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );

    expect(selectable.textSpan!.toPlainText(), displayed);
    expect(find.bySemanticsLabel(displayed), findsOneWidget);
    expect(
      selectable.textSpan!.children!
          .whereType<TextSpan>()
          .singleWhere((TextSpan span) => span.text == 'https://example.com')
          .recognizer,
      isNotNull,
    );

    translation.toggle();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(displayed), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
