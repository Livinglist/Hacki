import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/cubits/translation/translation_cubit.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/item_text.dart';
import 'package:hacki/services/native_translation_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _FakeTranslationService implements TranslationService {
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
  }) async => 'Bonjour monde: https://example.com';
}

void main() {
  late _MockPreferenceCubit preferences;
  late Duration originalVisibilityInterval;
  String? copiedText;
  String? lookupUrl;

  const MethodChannel launcher = MethodChannel(
    'plugins.flutter.io/url_launcher',
  );

  setUp(() {
    L10n.reset();
    originalVisibilityInterval =
        VisibilityDetectorController.instance.updateInterval;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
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
    VisibilityDetectorController.instance.updateInterval =
        originalVisibilityInterval;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(launcher, null);
    L10n.reset();
  });

  Future<TranslationCubit> pumpTranslation(WidgetTester tester) async {
    final TranslationCubit translation = TranslationCubit(
      service: _FakeTranslationService(),
    );
    await translation.initialize(targetLanguage: 'fr');
    final Comment comment = Comment.fromJson(const <String, dynamic>{
      'id': 1,
      'text': 'Hi.',
      'type': 'comment',
    });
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

  testWidgets('reverse selection copies and looks up translated content', (
    WidgetTester tester,
  ) async {
    await pumpTranslation(tester);
    final EditableTextState editable = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    editable.widget.controller.selection = const TextSelection(
      baseOffset: 13,
      extentOffset: 8,
    );
    await tester.pump();
    final SelectableText selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    final AdaptiveTextSelectionToolbar menu =
        selectable.contextMenuBuilder!(
              tester.element(find.byType(SelectableText)),
              editable,
            )
            as AdaptiveTextSelectionToolbar;

    menu.buttonItems!
        .singleWhere((ContextMenuButtonItem item) => item.label == 'Wikipedia')
        .onPressed
        ?.call();
    await tester.pump();
    expect(lookupUrl, 'https://en.wikipedia.org/wiki/monde');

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
