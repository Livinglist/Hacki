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

/// Exercises the real item action callbacks without building a whole thread.
class _ActionButton extends StatefulWidget {
  /// Selects which action to exercise on [item].
  const _ActionButton(this.item, this.vouch);

  /// A story or comment whose status controls action eligibility.
  final Item item;

  /// Whether a tap exercises the vouch flow instead of flagging.
  final bool vouch;

  /// Gives the mixin a mounted context for confirmation and feedback.
  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> with ItemActionMixin {
  /// Chooses the same vouch direction as the menu for the active account.
  @override
  Widget build(BuildContext context) {
    final bool vouched = context
        .watch<AuthBloc>()
        .state
        .vouchedItemIds
        .contains(widget.item.id);
    return TextButton(
      onPressed: widget.vouch
          ? () => onVouchTapped(widget.item, unvouch: vouched)
          : () => onFlagTapped(widget.item),
      child: const Text('Action'),
    );
  }
}

/// Checks eligibility, confirmation and feedback for flags and vouches.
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

  // Restore the requested account state before tapping the action.
  Future<void> tapAction(
    WidgetTester tester,
    Item item, {
    bool loggedIn = true,
    bool flagged = false,
    bool vouch = false,
    bool vouched = false,
    int karma = 0,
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
    when(
      () => prefs.vouchedItemIds('me'),
    ).thenAnswer((_) async => <int>{if (vouched) item.id});
    when(
      () => prefs.updateVouchedItemIds('me', any()),
    ).thenAnswer((_) async {});
    final MockHackerNewsRepository hn = MockHackerNewsRepository();
    when(() => hn.fetchUser(id: 'me')).thenAnswer(
      (_) async => User.fromJson(<String, dynamic>{'id': 'me', 'karma': karma}),
    );
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: _ActionButton(item, vouch)),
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
    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
  }

  testWidgets('unvouch does not require new-vouch karma or confirmation', (
    WidgetTester tester,
  ) async {
    final Completer<bool> result = Completer<bool>();
    when(
      () => repository.vouch(id: 21, unvouch: true),
    ).thenAnswer((_) => result.future);
    await tapAction(tester, comment, vouch: true, vouched: true);
    verify(() => repository.vouch(id: 21, unvouch: true)).called(1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Vouch removed.'), findsNothing);
    result.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Vouch removed.'), findsOneWidget);
  });

  testWidgets('failed unvouch keeps the action available to retry', (
    WidgetTester tester,
  ) async {
    when(
      () => repository.vouch(id: 42, unvouch: true),
    ).thenAnswer((_) async => false);
    await tapAction(tester, story, vouch: true, vouched: true);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(find.text('Vouch removed.'), findsNothing);
    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
    verify(() => repository.vouch(id: 42, unvouch: true)).called(2);
  });

  testWidgets('adding a vouch still requires karma and confirmation', (
    WidgetTester tester,
  ) async {
    final Story dead = Story.fromJson(const <String, dynamic>{
      'id': 42,
      'by': 'alice',
      'dead': true,
    });
    when(() => repository.vouch(id: 42)).thenAnswer((_) async => true);
    await tapAction(tester, dead, vouch: true, karma: 31);
    expect(find.text('Vouch for this story?'), findsOneWidget);
    verifyNever(() => repository.vouch(id: 42));
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    verify(() => repository.vouch(id: 42)).called(1);
    expect(find.text('Story vouched!'), findsOneWidget);
  });

  testWidgets('users with too little karma cannot add a vouch', (
    WidgetTester tester,
  ) async {
    final Comment dead = Comment.fromJson(const <String, dynamic>{
      'id': 21,
      'dead': true,
    });
    await tapAction(tester, dead, vouch: true, karma: 30);
    expect(find.text('You need more than 30 karma to vouch.'), findsOneWidget);
    verifyNever(() => repository.vouch(id: 21));
  });

  testWidgets('waits for confirmation before reporting a story flag', (
    WidgetTester tester,
  ) async {
    final Completer<bool> result = Completer<bool>();
    when(() => repository.flag(id: 42)).thenAnswer((_) => result.future);
    await tapAction(tester, story);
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
    await tapAction(tester, comment, flagged: true);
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
    await tapAction(tester, story, flagged: true);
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
    await tapAction(tester, comment);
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
    await tapAction(tester, story, loggedIn: false);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Log in'), findsOneWidget);
    verifyNever(() => repository.flag(id: 42));
  });
}
