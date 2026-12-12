import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:material_ui/material_ui.dart';

class _ControlledTranslationService implements TranslationService {
  final Map<(int, String, String), List<Completer<String>>> requests =
      <(int, String, String), List<Completer<String>>>{};

  int get requestCount => requests.values.fold<int>(
    0,
    (int count, List<Completer<String>> requests) => count + requests.length,
  );

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) {
    final Completer<String> response = Completer<String>();
    requests
        .putIfAbsent((
          commentId,
          text,
          targetLanguage,
        ), () => <Completer<String>>[])
        .add(response);
    return response.future;
  }

  Completer<String> response(int commentId, String source, String target) =>
      requests[(commentId, source, target)]!.last;
}

void main() {
  late _ControlledTranslationService service;
  late TranslationCubit cubit;

  setUp(() async {
    service = _ControlledTranslationService();
    cubit = TranslationCubit(service: service);
    await cubit.initialize(targetLanguage: 'es');
  });

  tearDown(() async {
    await cubit.close();
  });

  Future<void> completeTranslation(
    int commentId,
    String source,
    String translated,
  ) async {
    final Future<void> request = cubit.translate(
      commentId: commentId,
      source: source,
    );
    service
        .response(commentId, source, cubit.state.targetLanguage!)
        .complete(translated);
    await request;
  }

  Future<void> pumpDisplay(WidgetTester tester, Widget display) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<TranslationCubit>.value(
          value: cubit,
          child: Scaffold(body: display),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  Widget display({int commentId = 1, String source = 'Hello'}) =>
      TranslatedText(
        commentId: commentId,
        source: source,
        builder: (_, String text) => Text(text),
        child: Text(source),
      );

  testWidgets('without a controller the original remains readable', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: display()));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(service.requestCount, 0);
  });

  for (final bool offscreen in <bool>[false, true]) {
    testWidgets('display never requests native work when '
        '${offscreen ? 'off-screen' : 'visible'}', (WidgetTester tester) async {
      await pumpDisplay(
        tester,
        SingleChildScrollView(
          child: Column(
            children: <Widget>[
              if (offscreen) const SizedBox(height: 2000),
              display(),
            ],
          ),
        ),
      );
      expect(service.requestCount, 0);

      if (offscreen) {
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -2200),
        );
        await tester.pumpAndSettle();
      }
      cubit
        ..toggle()
        ..toggle()
        ..setTargetLanguage('fr');
      await tester.pumpAndSettle();
      expect(service.requestCount, 0);
      expect(find.text('Hello'), findsOneWidget);
    });
  }

  testWidgets('controller work updates display and hide restores originals', (
    WidgetTester tester,
  ) async {
    await pumpDisplay(tester, display());
    expect(find.text('Hello'), findsOneWidget);
    expect(service.requestCount, 0);

    await completeTranslation(1, 'Hello', 'Hola');
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    expect(service.requestCount, 1);

    cubit.toggle();
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Hola'), findsNothing);

    cubit.toggle();
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    expect(service.requestCount, 1);
  });

  testWidgets('hiding during controller work ignores its late result', (
    WidgetTester tester,
  ) async {
    await pumpDisplay(tester, display());
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    cubit.toggle();
    service.response(1, 'Hello', 'es').complete('Hola');
    await request;
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Hola'), findsNothing);
    expect(service.requestCount, 1);
  });

  testWidgets(
    'comment ID and source changes select only matching cached text',
    (WidgetTester tester) async {
      final ValueNotifier<(int, String)> source = ValueNotifier<(int, String)>((
        1,
        'Hello',
      ));
      addTearDown(source.dispose);
      await completeTranslation(1, 'Hello', 'First translation');
      await completeTranslation(2, 'Hello', 'Second translation');
      await pumpDisplay(
        tester,
        ValueListenableBuilder<(int, String)>(
          valueListenable: source,
          builder: (BuildContext context, (int, String) value, Widget? child) =>
              display(commentId: value.$1, source: value.$2),
        ),
      );
      expect(find.text('First translation'), findsOneWidget);

      source.value = (2, 'Hello');
      await tester.pumpAndSettle();
      expect(find.text('Second translation'), findsOneWidget);
      expect(find.text('First translation'), findsNothing);

      source.value = (2, 'Edited');
      await tester.pumpAndSettle();
      expect(find.text('Edited'), findsOneWidget);
      expect(find.text('Second translation'), findsNothing);
      expect(service.requestCount, 2);
      await completeTranslation(2, 'Edited', 'Editado');
      await tester.pumpAndSettle();
      expect(find.text('Editado'), findsOneWidget);

      source.value = (1, 'Hello');
      await tester.pumpAndSettle();
      expect(find.text('First translation'), findsOneWidget);
      expect(service.requestCount, 3);
    },
  );

  testWidgets('unrelated emissions do not rebuild the displayed translation', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<(int, String)> source = ValueNotifier<(int, String)>((
      1,
      'Hello',
    ));
    addTearDown(source.dispose);
    int builds = 0;
    await completeTranslation(1, 'Hello', 'Hola');
    await pumpDisplay(
      tester,
      ValueListenableBuilder<(int, String)>(
        valueListenable: source,
        builder: (BuildContext context, (int, String) value, Widget? child) =>
            TranslatedText(
              commentId: value.$1,
              source: value.$2,
              builder: (_, String text) {
                builds++;
                return Text(text);
              },
              child: Text(value.$2),
            ),
      ),
    );
    expect(find.text('Hola'), findsOneWidget);
    final int initialBuilds = builds;

    final Future<void> unrelated = cubit.translate(
      commentId: 2,
      source: 'Unrelated',
    );
    await tester.pumpAndSettle();
    expect(builds, initialBuilds);
    service.response(2, 'Unrelated', 'es').complete('Otro');
    await unrelated;
    await tester.pumpAndSettle();
    expect(builds, initialBuilds);

    // Re-keying must read the latest state even though the old display skipped
    // the unrelated translation's update.
    source.value = (2, 'Unrelated');
    await tester.pumpAndSettle();
    expect(find.text('Otro'), findsOneWidget);
    expect(builds, initialBuilds + 1);

    cubit.setTargetLanguage('fr');
    await tester.pumpAndSettle();
    expect(find.text('Unrelated'), findsOneWidget);
    expect(service.requestCount, 2);
    await completeTranslation(2, 'Unrelated', 'Autre');
    await tester.pumpAndSettle();
    expect(find.text('Autre'), findsOneWidget);
  });
}
