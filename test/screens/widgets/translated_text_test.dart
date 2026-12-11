import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/translation/translation_cubit.dart';
import 'package:hacki/screens/widgets/translated_text.dart';
import 'package:hacki/services/native_translation_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _FakeTranslationService implements TranslationService {
  final Completer<String> response = Completer<String>();
  int requests = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
  }) {
    requests++;
    return response.future;
  }
}

void main() {
  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  testWidgets(
    'visible display translates and undo restores original immediately',
    (WidgetTester tester) async {
      final _FakeTranslationService service = _FakeTranslationService();
      final TranslationCubit cubit = TranslationCubit(service: service);
      await cubit.initialize(targetLanguage: 'es');
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<TranslationCubit>.value(
            value: cubit,
            child: TranslatedText(
              source: 'Hello',
              builder: (_, String text) => Text(text),
              child: const Text('Hello'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.requests, 1);
      service.response.complete('Hola');
      await tester.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);
      cubit.toggle();
      await tester.pumpAndSettle();
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('Hola'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
    },
  );

  testWidgets('off-screen content does not start native work', (
    WidgetTester tester,
  ) async {
    final _FakeTranslationService service = _FakeTranslationService();
    final TranslationCubit cubit = TranslationCubit(service: service);
    await cubit.initialize(targetLanguage: 'es');
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<TranslationCubit>.value(
          value: cubit,
          child: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                const SizedBox(height: 2000),
                TranslatedText(
                  source: 'Hello',
                  builder: (_, String text) => Text(text),
                  child: const Text('Hello'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.requests, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  });
}
