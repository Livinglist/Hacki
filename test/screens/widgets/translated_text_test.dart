import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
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

class _ControlledTranslationService implements TranslationService {
  _ControlledTranslationService({this.availability});

  final Completer<bool>? availability;
  final Map<(String, String), List<Completer<String>>> requests =
      <(String, String), List<Completer<String>>>{};

  @override
  Future<bool> isAvailable() =>
      availability?.future ?? Future<bool>.value(true);

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
  }) {
    final Completer<String> response = Completer<String>();
    requests
        .putIfAbsent((text, targetLanguage), () => <Completer<String>>[])
        .add(response);
    return response.future;
  }

  Completer<String> response(String source, String target) =>
      requests[(source, target)]!.last;
}

void main() {
  late Duration previousUpdateInterval;

  setUp(() {
    previousUpdateInterval =
        VisibilityDetectorController.instance.updateInterval;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  tearDown(() {
    VisibilityDetectorController.instance
      ..notifyNow()
      ..updateInterval = previousUpdateInterval;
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

  testWidgets(
    'delayed visibility starts translation while the screen is idle',
    (WidgetTester tester) async {
      VisibilityDetectorController.instance.updateInterval = const Duration(
        milliseconds: 200,
      );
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
      expect(service.requests, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // Only time passes: no tap, scrolling, or manually requested frame.
      await tester.pump(const Duration(milliseconds: 200));
      expect(service.requests, 1);
      service.response.complete('Hola');
      await tester.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);
      VisibilityDetectorController.instance
        ..updateInterval = Duration.zero
        ..notifyNow();
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
    },
  );

  testWidgets('availability completion requests the already visible source', (
    WidgetTester tester,
  ) async {
    final Completer<bool> availability = Completer<bool>();
    final _ControlledTranslationService service = _ControlledTranslationService(
      availability: availability,
    );
    final TranslationCubit cubit = TranslationCubit(service: service);
    final Future<void> initialization = cubit.initialize(targetLanguage: 'es');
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
    expect(service.requests, isEmpty);
    availability.complete(true);
    await initialization;
    await tester.pumpAndSettle();
    expect(service.requests[('Hello', 'es')], hasLength(1));
    service.response('Hello', 'es').complete('Hola');
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  });

  testWidgets('rebuilds only for relevant display changes', (
    WidgetTester tester,
  ) async {
    final _ControlledTranslationService service =
        _ControlledTranslationService();
    final TranslationCubit cubit = TranslationCubit(service: service);
    final ValueNotifier<String> source = ValueNotifier<String>('Hello');
    int builds = 0;
    await cubit.initialize(targetLanguage: 'es');
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<TranslationCubit>.value(
          value: cubit,
          child: ValueListenableBuilder<String>(
            valueListenable: source,
            builder: (BuildContext context, String value, Widget? child) =>
                TranslatedText(
                  source: value,
                  builder: (_, String text) {
                    builds++;
                    return Text(text);
                  },
                  child: Text(value),
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    service.response('Hello', 'es').complete('Hola');
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    final int initialBuilds = builds;

    final Future<void> unrelated = cubit.translate('Unrelated');
    await tester.pumpAndSettle();
    expect(builds, initialBuilds);
    service.response('Unrelated', 'es').complete('Otro');
    await unrelated;
    await tester.pumpAndSettle();
    expect(builds, initialBuilds);

    // A source change must read the latest state, including a translation whose
    // unrelated update was deliberately skipped by the previous BlocBuilder.
    source.value = 'Unrelated';
    await tester.pumpAndSettle();
    expect(find.text('Otro'), findsOneWidget);

    source.value = 'Goodbye';
    await tester.pumpAndSettle();
    expect(find.text('Goodbye'), findsOneWidget);
    service.response('Goodbye', 'es').complete('Adiós');
    await tester.pumpAndSettle();
    expect(find.text('Adiós'), findsOneWidget);
    expect(builds, greaterThan(initialBuilds));

    cubit.setTargetLanguage('fr');
    await tester.pumpAndSettle();
    expect(find.text('Goodbye'), findsOneWidget);
    service.response('Goodbye', 'fr').complete('Au revoir');
    await tester.pumpAndSettle();
    expect(find.text('Au revoir'), findsOneWidget);
    cubit.toggle();
    await tester.pumpAndSettle();
    expect(find.text('Goodbye'), findsOneWidget);
    cubit.toggle();
    await tester.pumpAndSettle();
    expect(find.text('Au revoir'), findsOneWidget);

    cubit.setTargetLanguage('de');
    await tester.pumpAndSettle();
    service.response('Goodbye', 'de').completeError(StateError('Unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Goodbye'), findsOneWidget);
    expect(cubit.state.failures, contains('Goodbye'));
    cubit.retry();
    await tester.pumpAndSettle();
    expect(service.requests[('Goodbye', 'de')], hasLength(2));
    service.response('Goodbye', 'de').complete('Auf Wiedersehen');
    await tester.pumpAndSettle();
    expect(find.text('Auf Wiedersehen'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    source.dispose();
    await cubit.close();
  });
}
