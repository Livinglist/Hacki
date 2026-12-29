import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/hacker_news_web_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mocks.dart';

class _MockWebRepository extends Mock implements HackerNewsWebRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MockAuthRepository mockAuthRepository = MockAuthRepository();
  final MockPreferenceRepository mockPreferenceRepository =
      MockPreferenceRepository();
  final MockHackerNewsRepository mockHackerNewsRepository =
      MockHackerNewsRepository();
  final MockSembastRepository mockSembastRepository = MockSembastRepository();
  final MockLogger mockLogger = MockLogger();
  locator.registerSingleton<Logger>(mockLogger);

  const int created = 0;
  const int delay = 1;
  const int karma = 2;
  const String about = 'about';
  const String id = 'id';

  const User tUser = User(
    about: about,
    created: created,
    delay: delay,
    id: id,
    karma: karma,
  );

  AuthBloc buildBloc({
    Stream<void> profileRetries = const Stream<void>.empty(),
    Stream<ThreadVouches>? threadVouches = const Stream<ThreadVouches>.empty(),
    PreferenceRepository? preferenceRepository,
  }) => AuthBloc(
    profileRetries: profileRetries,
    threadVouches: threadVouches,
    authRepository: mockAuthRepository,
    preferenceRepository: preferenceRepository ?? mockPreferenceRepository,
    hackerNewsRepository: mockHackerNewsRepository,
    sembastRepository: mockSembastRepository,
  );

  setUp(() {
    reset(mockPreferenceRepository);
    when(
      () => mockPreferenceRepository.flaggedItemIds(any()),
    ).thenAnswer((_) async => <int>{});
    when(
      () => mockPreferenceRepository.vouchedItemIds(any()),
    ).thenAnswer((_) async => <int>{});
  });

  group('AuthBloc', () {
    setUp(() {
      when(
        () => mockAuthRepository.loggedIn,
      ).thenAnswer((_) => Future<bool>.value(false));
    });

    test('initial state is AuthState.init', () {
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);
      expect(bloc.state, equals(const AuthState.init()));
    });

    test('listens to the registered web repository by default', () async {
      final _MockWebRepository web = _MockWebRepository();
      final StreamController<ThreadVouches> threads =
          StreamController<ThreadVouches>();
      addTearDown(threads.close);
      when(() => web.threadVouches).thenAnswer((_) => threads.stream);
      locator.registerSingleton<HackerNewsWebRepository>(web);
      addTearDown(locator.unregister<HackerNewsWebRepository>);

      final AuthBloc bloc = buildBloc(threadVouches: null);
      expect(threads.hasListener, isTrue);
      await bloc.close();
      expect(threads.hasListener, isFalse);
    });
  });

  group('AuthAppStarted', () {
    const String username = 'username';
    const String password = 'password';
    setUp(() {
      reset(mockAuthRepository);
      when(
        () => mockAuthRepository.username,
      ).thenAnswer((_) => Future<String?>.value(username));
      when(
        () => mockHackerNewsRepository.fetchUser(id: username),
      ).thenAnswer((_) => Future<User>.value(tUser));
      when(
        () => mockAuthRepository.loggedIn,
      ).thenAnswer((_) => Future<bool>.value(false));
    });

    blocTest<AuthBloc, AuthState>(
      'initialize',
      build: buildBloc,
      expect: () => <AuthState>[
        const AuthState.init().copyWith(status: Status.success),
      ],
      verify: (_) {
        verify(() => mockAuthRepository.loggedIn).called(1);
        verifyNever(() => mockAuthRepository.username);
        verifyNever(() => mockHackerNewsRepository.fetchUser(id: username));
      },
    );

    blocTest<AuthBloc, AuthState>(
      'sign in',
      build: () {
        when(
          () =>
              mockAuthRepository.login(username: username, password: password),
        ).thenAnswer((_) => Future<bool>.value(true));
        return buildBloc();
      },
      act: (AuthBloc bloc) => bloc
        ..add(AuthToggleAgreeToEULA())
        ..add(AuthLogin(username: username, password: password)),
      expect: () => <AuthState>[
        const AuthState(
          user: User.empty(),
          isLoggedIn: false,
          status: Status.success,
          agreedToEULA: false,
        ),
        const AuthState(
          user: User.empty(),
          isLoggedIn: false,
          status: Status.success,
          agreedToEULA: true,
        ),
        const AuthState(
          user: User.empty(),
          isLoggedIn: false,
          status: Status.inProgress,
          agreedToEULA: true,
        ),
        const AuthState(
          user: tUser,
          isLoggedIn: true,
          status: Status.success,
          agreedToEULA: true,
        ),
      ],
      verify: (_) {
        verify(
          () =>
              mockAuthRepository.login(username: username, password: password),
        ).called(1);
        verify(
          () => mockHackerNewsRepository.fetchUser(id: username),
        ).called(1);
      },
    );
  });

  const AuthState pendingProfile = AuthState(
    user: User.emptyWithId(id),
    isLoggedIn: true,
    isProfilePending: true,
    status: Status.success,
    agreedToEULA: false,
  );
  const AuthState loggedInState = AuthState(
    user: tUser,
    isLoggedIn: true,
    status: Status.success,
    agreedToEULA: false,
  );

  group('Web login', () {
    setUp(() {
      reset(mockAuthRepository);
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => false);
      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((_) async => tUser);
    });

    test('credentials never appear in logged events', () {
      expect(AuthWebLogin('user=secret').toString(), isNot(contains('secret')));
      expect(
        AuthLogin(username: id, password: 'secret').toString(),
        isNot(contains('secret')),
      );
    });

    test('loads the verified profile without a password login', () async {
      when(
        () => mockAuthRepository.loginWithCookie('user=fresh'),
      ).thenAnswer((_) async => id);
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);
      await pumpEventQueue();
      bloc.add(AuthWebLogin('user=fresh'));
      expect(
        await bloc.stream.firstWhere((AuthState state) => state.isLoggedIn),
        loggedInState,
      );
      verifyNever(
        () => mockAuthRepository.login(
          username: any(named: 'username'),
          password: any(named: 'password'),
        ),
      );
    });

    test('keeps the current account if reauthentication fails', () async {
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(() => mockAuthRepository.username).thenAnswer((_) async => id);
      when(
        () =>
            mockAuthRepository.loginWithCookie('user=other', expectedUser: id),
      ).thenAnswer((_) async => null);
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);
      await bloc.profileReadyStream.first;
      bloc.add(AuthWebLogin('user=other'));
      expect(
        await bloc.stream.firstWhere(
          (AuthState state) => state.status.hasError,
        ),
        loggedInState.copyWith(status: Status.failure),
      );
    });
  });

  group('Saved account', () {
    late StreamController<void> retries;

    setUp(() {
      reset(mockAuthRepository);
      reset(mockHackerNewsRepository);
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(() => mockAuthRepository.username).thenAnswer((_) async => id);
      retries = StreamController<void>();
    });

    AuthBloc buildSavedAccountBloc() {
      final AuthBloc bloc = buildBloc(profileRetries: retries.stream);
      addTearDown(() async {
        await bloc.close();
        expect(retries.hasListener, isFalse);
        await retries.close();
      });
      return bloc;
    }

    test(
      'stays signed in offline and loads the profile on reconnect',
      () async {
        when(
          () => mockHackerNewsRepository.fetchUser(id: id),
        ).thenThrow(const SocketException('offline'));
        final AuthBloc bloc = buildSavedAccountBloc();
        final Future<AuthState> ready = bloc.profileReadyStream.first;

        expect(await bloc.stream.first, pendingProfile);
        await pumpEventQueue();
        expect(bloc.state, pendingProfile);
        verify(() => mockHackerNewsRepository.fetchUser(id: id)).called(1);

        when(
          () => mockHackerNewsRepository.fetchUser(id: id),
        ).thenAnswer((_) async => tUser);
        retries.add(null);
        expect(await ready, loggedInState);

        retries.add(null);
        await pumpEventQueue();
        verify(() => mockHackerNewsRepository.fetchUser(id: id)).called(1);
        verifyNever(
          () => mockAuthRepository.login(
            username: any(named: 'username'),
            password: any(named: 'password'),
          ),
        );
      },
    );

    test('reconnect replaces a stalled profile request', () async {
      final Completer<User?> stalled = Completer<User?>();
      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((_) => stalled.future);
      final AuthBloc bloc = buildSavedAccountBloc();

      expect(await bloc.stream.first, pendingProfile);
      await pumpEventQueue();
      verify(() => mockHackerNewsRepository.fetchUser(id: id)).called(1);

      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((_) async => tUser);
      retries.add(null);
      expect(await bloc.profileReadyStream.first, loggedInState);

      stalled.complete(null);
      await pumpEventQueue();
      expect(bloc.state, loggedInState);
    });

    test('a user without public activity needs no retry', () async {
      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((_) async => null);
      final AuthBloc bloc = buildSavedAccountBloc();
      expect(
        await bloc.profileReadyStream.first,
        pendingProfile.copyWith(isProfilePending: false),
      );

      retries.add(null);
      await pumpEventQueue();
      verify(() => mockHackerNewsRepository.fetchUser(id: id)).called(1);
    });

    test('ignores a late profile and reconnect after logout', () async {
      final Completer<User?> profile = Completer<User?>();
      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((_) => profile.future);
      when(mockAuthRepository.logout).thenAnswer((_) async {});
      when(
        () => mockPreferenceRepository.updateUnreadCommentsIds(any()),
      ).thenAnswer((_) async {});
      when(mockSembastRepository.deleteCachedComments).thenAnswer((_) async {});

      final AuthBloc bloc = buildSavedAccountBloc();
      expect(await bloc.stream.first, pendingProfile);
      await pumpEventQueue();
      bloc.add(AuthLogout());
      expect(await bloc.stream.first, const AuthState.init());

      profile.complete(tUser);
      retries.add(null);
      await pumpEventQueue();
      expect(bloc.state, const AuthState.init());
      verify(() => mockHackerNewsRepository.fetchUser(id: id)).called(1);
    });
  });

  group('AuthLogout', () {
    setUp(() {
      reset(mockAuthRepository);
      reset(mockHackerNewsRepository);
      reset(mockSembastRepository);
      when(
        () => mockAuthRepository.loggedIn,
      ).thenAnswer((Invocation _) async => true);
      when(
        () => mockAuthRepository.username,
      ).thenAnswer((Invocation _) async => id);
      when(
        () => mockHackerNewsRepository.fetchUser(id: id),
      ).thenAnswer((Invocation _) async => tUser);
    });

    final List<Completer<void>> operationStarted =
        List<Completer<void>>.generate(3, (int _) => Completer<void>());
    final List<Completer<void>> operationCompleted =
        List<Completer<void>>.generate(3, (int _) => Completer<void>());

    Future<void> waitForOperation(int index) {
      operationStarted[index].complete();
      return operationCompleted[index].future;
    }

    blocTest<AuthBloc, AuthState>(
      'emits logged-out state only after logout and cleanup complete',
      build: () {
        when(
          mockAuthRepository.logout,
        ).thenAnswer((Invocation _) => waitForOperation(0));
        when(
          () => mockPreferenceRepository.updateUnreadCommentsIds(any()),
        ).thenAnswer((Invocation _) => waitForOperation(1));
        when(
          mockSembastRepository.deleteCachedComments,
        ).thenAnswer((Invocation _) => waitForOperation(2));
        return buildBloc();
      },
      act: (AuthBloc bloc) async {
        await bloc.profileReadyStream.first;
        bloc.add(AuthLogout());
        try {
          for (int index = 0; index < operationStarted.length; index++) {
            await operationStarted[index].future;
            expect(bloc.state, loggedInState);
            operationCompleted[index].complete();
          }
          await bloc.stream.firstWhere((AuthState state) => !state.isLoggedIn);
        } finally {
          for (final Completer<void> operation in operationCompleted) {
            if (!operation.isCompleted) operation.complete();
          }
        }
      },
      expect: () => <AuthState>[
        pendingProfile,
        loggedInState,
        const AuthState.init(),
      ],
      verify: (AuthBloc _) {
        verifyInOrder(<Future<void> Function()>[
          mockAuthRepository.logout,
          () => mockPreferenceRepository.updateUnreadCommentsIds(<int>[]),
          mockSembastRepository.deleteCachedComments,
        ]);
      },
    );

    const List<String> operationNames = <String>[
      'logout',
      'unread comments cleanup',
      'cached comments cleanup',
    ];
    for (final int failingOperation in <int>[0, 1, 2]) {
      final StateError error = StateError('Logout operation failed');

      Future<void> completeOperation(int index) async {
        if (index == failingOperation) throw error;
      }

      blocTest<AuthBloc, AuthState>(
        'does not emit logged-out state when '
        '${operationNames[failingOperation]} fails',
        build: () {
          when(
            mockAuthRepository.logout,
          ).thenAnswer((Invocation _) => completeOperation(0));
          when(
            () => mockPreferenceRepository.updateUnreadCommentsIds(any()),
          ).thenAnswer((Invocation _) => completeOperation(1));
          when(
            mockSembastRepository.deleteCachedComments,
          ).thenAnswer((Invocation _) => completeOperation(2));
          return buildBloc();
        },
        act: (AuthBloc bloc) async {
          await bloc.profileReadyStream.first;
          bloc.add(AuthLogout());
        },
        expect: () => <AuthState>[pendingProfile, loggedInState],
        errors: () => <Object>[error],
        verify: (AuthBloc bloc) => expect(bloc.state, loggedInState),
      );
    }
  });

  Future<AuthBloc> restore() async {
    final AuthBloc bloc = buildBloc(
      preferenceRepository: PreferenceRepository(),
    );
    addTearDown(bloc.close);
    await bloc.profileReadyStream.first;
    return bloc;
  }

  group('AuthFlag', () {
    final Story story = Story.fromJson(const <String, dynamic>{'id': 42});
    final Comment comment = Comment.fromJson(const <String, dynamic>{'id': 21});

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      reset(mockAuthRepository);
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(() => mockAuthRepository.username).thenAnswer((_) async => id);
      when(
        () => mockHackerNewsRepository.fetchUser(id: any(named: 'id')),
      ).thenAnswer((_) async => null);
    });

    Future<bool> flag(AuthBloc bloc, Item item, {bool unflag = false}) {
      final Completer<bool> result = Completer<bool>();
      bloc.add(
        AuthFlag(
          item: item,
          unflag: unflag,
          onResult: ({required bool success}) => result.complete(success),
        ),
      );
      return result.future;
    }

    test('restores flags and removes only the unflagged item', () async {
      when(
        () => mockAuthRepository.flag(id: any(named: 'id')),
      ).thenAnswer((_) async => true);
      when(
        () => mockAuthRepository.flag(id: story.id, unflag: true),
      ).thenAnswer((_) async => true);
      final AuthBloc bloc = await restore();
      expect(await flag(bloc, story), isTrue);
      expect(await flag(bloc, comment), isTrue);
      expect(bloc.state.flaggedItemIds, <int>{story.id, comment.id});

      final AuthBloc restored = await restore();
      expect(restored.state.flaggedItemIds, <int>{story.id, comment.id});
      expect(await flag(restored, story, unflag: true), isTrue);
      expect(restored.state.flaggedItemIds, <int>{comment.id});
      expect((await restore()).state.flaggedItemIds, <int>{comment.id});
    });

    test('a dead story can lose a saved flag but cannot be flagged', () async {
      final Story deadStory = Story.fromJson(const <String, dynamic>{
        'id': 42,
        'title': 'A link story',
        'dead': true,
      });
      final BuildableStory item = BuildableStory.fromTitleOnlyStory(
        deadStory.copyWith(hidden: false),
      );
      await PreferenceRepository().updateFlaggedItemIds(id, <int>{item.id});
      when(
        () => mockAuthRepository.flag(id: item.id, unflag: true),
      ).thenAnswer((_) async => true);
      final AuthBloc bloc = await restore();

      expect(await flag(bloc, item, unflag: true), isTrue);
      expect(bloc.state.flaggedItemIds, isEmpty);
      expect((await restore()).state.flaggedItemIds, isEmpty);
      expect(await flag(bloc, item), isFalse);
      verifyNever(() => mockAuthRepository.flag(id: item.id));
    });

    test('a deleted story cannot be unflagged', () async {
      final Story deleted = Story.fromJson(const <String, dynamic>{
        'id': 42,
        'deleted': true,
      });
      final BuildableStory item = BuildableStory.fromTitleOnlyStory(
        deleted.copyWith(hidden: false),
      );
      await PreferenceRepository().updateFlaggedItemIds(id, <int>{item.id});
      final AuthBloc bloc = await restore();

      expect(await flag(bloc, item, unflag: true), isFalse);
      verifyNever(() => mockAuthRepository.flag(id: item.id, unflag: true));
      expect(bloc.state.flaggedItemIds, contains(item.id));
    });

    test('flag changes do not trigger profile reloads', () async {
      when(
        () => mockAuthRepository.flag(id: story.id),
      ).thenAnswer((_) async => true);
      final AuthBloc bloc = buildBloc(
        preferenceRepository: PreferenceRepository(),
      );
      final Future<List<AuthState>> profiles = bloc.profileReadyStream.toList();
      await bloc.profileReadyStream.first;
      expect(await flag(bloc, story), isTrue);
      await bloc.close();
      expect(await profiles, hasLength(1));
    });

    test('clears flags at logout and restores them per account', () async {
      when(mockAuthRepository.logout).thenAnswer((_) async {});
      when(mockSembastRepository.deleteCachedComments).thenAnswer((_) async {});
      when(
        () => mockAuthRepository.login(username: 'other', password: 'pw'),
      ).thenAnswer((_) async => true);
      final PreferenceRepository prefs = PreferenceRepository();
      await prefs.updateFlaggedItemIds(id, <int>{story.id});
      await prefs.updateFlaggedItemIds('other', <int>{comment.id});
      final AuthBloc bloc = await restore();
      expect(bloc.state.flaggedItemIds, <int>{story.id});

      bloc.add(AuthLogout());
      expect((await bloc.stream.first).flaggedItemIds, isEmpty);
      bloc.add(AuthLogin(username: 'other', password: 'pw'));
      await bloc.stream.firstWhere((AuthState state) => state.isLoggedIn);
      expect(bloc.state.flaggedItemIds, <int>{comment.id});
      expect(await prefs.flaggedItemIds(id), <int>{story.id});
    });

    test('keeps saved flags unchanged when either request fails', () async {
      when(
        () => mockAuthRepository.flag(id: story.id),
      ).thenAnswer((_) async => false);
      when(
        () => mockAuthRepository.flag(id: comment.id, unflag: true),
      ).thenThrow(const SocketException('offline'));
      await PreferenceRepository().updateFlaggedItemIds(id, <int>{comment.id});
      final AuthBloc bloc = await restore();

      expect(await flag(bloc, story), isFalse);
      expect(await flag(bloc, comment, unflag: true), isFalse);
      expect(bloc.state.flaggedItemIds, <int>{comment.id});
      expect((await restore()).state.flaggedItemIds, <int>{comment.id});
    });
  });

  group('AuthVouch', () {
    final Comment deadComment = Comment.fromJson(const <String, dynamic>{
      'id': 42,
      'by': 'someone',
      'text': 'A dead comment',
      'dead': true,
    });

    Future<bool> vouch(AuthBloc bloc, {Item? item, bool unvouch = false}) {
      final Completer<bool> result = Completer<bool>();
      bloc.add(
        AuthVouch(
          item: item ?? deadComment,
          unvouch: unvouch,
          onResult: ({required bool success}) => result.complete(success),
        ),
      );
      return result.future;
    }

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      reset(mockAuthRepository);
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(() => mockAuthRepository.username).thenAnswer((_) async => id);
      when(
        () => mockHackerNewsRepository.fetchUser(id: any(named: 'id')),
      ).thenAnswer((_) async => null);
    });

    test('can undo a saved vouch while the comment is still dead', () async {
      when(
        () => mockAuthRepository.vouch(id: 42),
      ).thenAnswer((_) async => true);
      when(
        () => mockAuthRepository.vouch(id: 42, unvouch: true),
      ).thenAnswer((_) async => true);
      final AuthBloc bloc = await restore();

      expect(await vouch(bloc), isTrue);
      expect(bloc.state.vouchedItemIds, <int>{42});
      final AuthBloc relaunched = await restore();
      expect(relaunched.state.vouchedItemIds, <int>{42});
      expect(await vouch(relaunched, unvouch: true), isTrue);
      expect(relaunched.state.vouchedItemIds, isEmpty);
      expect(await PreferenceRepository().vouchedItemIds(id), isEmpty);
      verify(() => mockAuthRepository.vouch(id: 42)).called(1);
      verify(() => mockAuthRepository.vouch(id: 42, unvouch: true)).called(1);
    });

    test(
      'rejects both actions on live items even with a saved vouch',
      () async {
        final Comment restored = Comment.fromJson(const <String, dynamic>{
          'id': 42,
        });
        final Story live = Story.fromJson(const <String, dynamic>{'id': 21});
        await PreferenceRepository().updateVouchedItemIds(id, <int>{42});
        final AuthBloc bloc = await restore();

        expect(await vouch(bloc, item: restored, unvouch: true), isFalse);
        expect(await vouch(bloc, item: live), isFalse);
        verifyNever(() => mockAuthRepository.vouch(id: 42, unvouch: true));
        verifyNever(() => mockAuthRepository.vouch(id: 21));
      },
    );

    test('cannot unvouch a dead item without a previous vouch', () async {
      final AuthBloc bloc = await restore();

      expect(await vouch(bloc, unvouch: true), isFalse);
      verifyNever(() => mockAuthRepository.vouch(id: 42, unvouch: true));
    });

    test('keeps saved vouches when adding or removing one fails', () async {
      final PreferenceRepository prefs = PreferenceRepository();
      await prefs.updateVouchedItemIds(id, <int>{42});
      final AuthBloc bloc = await restore();
      when(
        () => mockAuthRepository.vouch(id: 42, unvouch: true),
      ).thenThrow(const SocketException('offline'));
      when(
        () => mockAuthRepository.vouch(id: 21),
      ).thenAnswer((_) async => false);
      final Comment other = Comment.fromJson(const <String, dynamic>{
        'id': 21,
        'dead': true,
      });
      expect(await vouch(bloc, unvouch: true), isFalse);
      expect(await vouch(bloc, item: other), isFalse);
      expect(bloc.state.vouchedItemIds, <int>{42});
      expect(await prefs.vouchedItemIds(id), <int>{42});
    });

    test('ignores a late vouch after logout and a web login', () async {
      final Completer<bool> pending = Completer<bool>();
      when(
        () => mockAuthRepository.vouch(id: 42),
      ).thenAnswer((_) => pending.future);
      when(mockAuthRepository.logout).thenAnswer((_) async {});
      when(mockSembastRepository.deleteCachedComments).thenAnswer((_) async {});
      when(
        () => mockAuthRepository.loginWithCookie('user=other'),
      ).thenAnswer((_) async => 'other');
      final PreferenceRepository prefs = PreferenceRepository();
      await prefs.updateVouchedItemIds(id, <int>{21});
      await prefs.updateVouchedItemIds('other', <int>{12});
      final AuthBloc bloc = await restore();
      final Future<bool> result = vouch(bloc);
      await pumpEventQueue();
      expect(bloc.state.vouchedItemIds, <int>{21});
      bloc.add(AuthLogout());
      expect((await bloc.stream.first).vouchedItemIds, isEmpty);
      bloc.add(AuthWebLogin('user=other'));
      await bloc.stream.firstWhere((AuthState state) => state.isLoggedIn);
      pending.complete(true);
      expect(await result, isFalse);
      expect(bloc.state.vouchedItemIds, <int>{12});
      expect(await prefs.vouchedItemIds(id), <int>{21});
      expect(await prefs.vouchedItemIds('other'), <int>{12});
    });

    test('merges only explicit vouches from the active account', () async {
      final StreamController<ThreadVouches> threads =
          StreamController<ThreadVouches>();
      addTearDown(threads.close);
      final PreferenceRepository prefs = PreferenceRepository();
      await prefs.updateVouchedItemIds(id, <int>{21, 42});
      final AuthBloc bloc = buildBloc(
        threadVouches: threads.stream,
        preferenceRepository: prefs,
      );
      final Future<List<AuthState>> profiles = bloc.profileReadyStream.toList();
      await bloc.profileReadyStream.first;
      threads
        ..add((username: 'other', vouched: <int, bool>{21: false}))
        ..add((username: id, vouched: <int, bool>{42: false, 12: true}));
      await pumpEventQueue();
      expect(bloc.state.vouchedItemIds, <int>{21, 12});
      expect(await prefs.vouchedItemIds(id), <int>{21, 12});
      expect(await prefs.vouchedItemIds('other'), isEmpty);
      verifyNever(mockAuthRepository.sessionCookie);
      verifyNever(() => mockAuthRepository.vouch(id: any(named: 'id')));
      await bloc.close();
      expect(threads.hasListener, isFalse);
      expect(await profiles, hasLength(1));
    });

    test('fails without asking Hacker News when logged out', () async {
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => false);
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);

      expect(await vouch(bloc), isFalse);
      verifyNever(() => mockAuthRepository.vouch(id: any(named: 'id')));
    });

    test('does not vouch for deleted comments', () async {
      final Comment deleted = Comment.fromJson(const <String, dynamic>{
        'id': 42,
        'deleted': true,
        'dead': true,
      });
      final AuthBloc bloc = await restore();
      expect(await vouch(bloc, item: deleted), isFalse);
      verifyNever(() => mockAuthRepository.vouch(id: 42));
    });
  });
}
