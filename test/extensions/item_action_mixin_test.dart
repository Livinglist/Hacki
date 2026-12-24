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

  Future<void> openFlagDialog(
    WidgetTester tester,
    Item item, {
    bool loggedIn = true,
  }) async {
    when(() => repository.loggedIn).thenAnswer((_) async => loggedIn);
    when(() => repository.username).thenAnswer((_) async => 'me');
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
          preferenceRepository: MockPreferenceRepository(),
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
    await openFlagDialog(tester, story);
    expect(find.text('Flag this story posted by alice?'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    verify(() => repository.flag(id: 42)).called(1);
    expect(find.byType(SnackBar), findsNothing);

    result.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Story flagged!'), findsOneWidget);
  });

  testWidgets('a failed comment request shows an error', (
    WidgetTester tester,
  ) async {
    when(
      () => repository.flag(id: 21),
    ).thenThrow(const SocketException('offline'));
    await openFlagDialog(tester, comment);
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
    await openFlagDialog(tester, story, loggedIn: false);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Log in'), findsOneWidget);
    verifyNever(() => repository.flag(id: 42));
  });
}
