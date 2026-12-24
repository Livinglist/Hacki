import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mocks.dart';

class _FlagButton extends StatefulWidget {
  const _FlagButton(this.item);

  final Item item;

  @override
  State<_FlagButton> createState() => _FlagButtonState();
}

class _FlagButtonState extends State<_FlagButton> with ItemActionMixin {
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => onFlagTapped(widget.item),
    child: const Text('Flag'),
  );
}

void main() {
  final Story story = Story.fromJson(const <String, dynamic>{
    'id': 42,
    'by': 'alice',
  });
  final Comment comment = Comment.fromJson(const <String, dynamic>{
    'id': 21,
    'by': 'bob',
  });
  late MockAuthRepository repository;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    repository = MockAuthRepository();
  });

  tearDown(locator.reset);

  Future<void> tapFlag(
    WidgetTester tester,
    Item item, {
    bool loggedIn = true,
    bool flagged = false,
  }) async {
    when(() => repository.loggedIn).thenAnswer((_) async => loggedIn);
    when(() => repository.username).thenAnswer((_) async => 'me');
    final MockPreferenceRepository prefs = MockPreferenceRepository();
    when(
      () => prefs.flaggedItemIds('me'),
    ).thenAnswer((_) async => <int>{if (flagged) item.id});
    when(
      () => prefs.updateFlaggedItemIds('me', any()),
    ).thenAnswer((_) async {});
    final MockHackerNewsRepository hn = MockHackerNewsRepository();
    when(() => hn.fetchUser(id: 'me')).thenAnswer((_) async => null);
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: _FlagButton(item)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>(
        lazy: false,
        create: (_) => AuthBloc(
          profileRetries: const Stream<void>.empty(),
          authRepository: repository,
          preferenceRepository: prefs,
          hackerNewsRepository: hn,
          sembastRepository: MockSembastRepository(),
        ),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flag'));
    await tester.pumpAndSettle();
  }

  testWidgets('waits for confirmation before reporting a story flag', (
    WidgetTester tester,
  ) async {
    final Completer<bool> result = Completer<bool>();
    when(() => repository.flag(id: 42)).thenAnswer((_) => result.future);
    await tapFlag(tester, story);
    expect(find.text('Flag this story posted by alice?'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    verify(() => repository.flag(id: 42)).called(1);
    expect(find.byType(SnackBar), findsNothing);

    result.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Story flagged!'), findsOneWidget);
  });

  testWidgets('removes a saved comment flag without asking to flag again', (
    WidgetTester tester,
  ) async {
    when(
      () => repository.flag(id: 21, unflag: true),
    ).thenAnswer((_) async => true);
    await tapFlag(tester, comment, flagged: true);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Comment unflagged!'), findsOneWidget);
    verify(() => repository.flag(id: 21, unflag: true)).called(1);
  });

  testWidgets('reports an unconfirmed flag removal', (
    WidgetTester tester,
  ) async {
    when(
      () => repository.flag(id: 42, unflag: true),
    ).thenAnswer((_) async => false);
    await tapFlag(tester, story, flagged: true);
    expect(find.text('Story unflagged!'), findsNothing);
    expect(
      find.text('Could not confirm flag removal on Hacker News.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed comment request shows an error', (
    WidgetTester tester,
  ) async {
    when(
      () => repository.flag(id: 21),
    ).thenThrow(const SocketException('offline'));
    await tapFlag(tester, comment);
    expect(find.text('Flag this comment posted by bob?'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(find.text('Comment flagged!'), findsNothing);
    expect(
      find.text('Could not confirm the flag on Hacker News.'),
      findsOneWidget,
    );
  });

  testWidgets('offers to log in instead of submitting a flag', (
    WidgetTester tester,
  ) async {
    await tapFlag(tester, story, loggedIn: false);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Log in'), findsOneWidget);
    verifyNever(() => repository.flag(id: 42));
  });
}
