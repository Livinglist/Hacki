import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

void main() {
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

  group('AuthBloc', () {
    setUp(() {
      when(
        () => mockAuthRepository.loggedIn,
      ).thenAnswer((_) => Future<bool>.value(false));
    });

    test('initial state is AuthState.init', () {
      expect(
        AuthBloc(
          authRepository: mockAuthRepository,
          preferenceRepository: mockPreferenceRepository,
          hackerNewsRepository: mockHackerNewsRepository,
          sembastRepository: mockSembastRepository,
        ).state,
        equals(const AuthState.init()),
      );
    });
  });

  group('AuthAppStarted', () {
    const String username = 'username';
    const String password = 'password';
    setUp(() {
      when(
        () => mockAuthRepository.username,
      ).thenAnswer((_) => Future<String?>.value(username));
      when(
        () => mockAuthRepository.password,
      ).thenAnswer((_) => Future<String>.value(password));
      when(
        () => mockHackerNewsRepository.fetchUser(id: username),
      ).thenAnswer((_) => Future<User>.value(tUser));
      when(
        () => mockAuthRepository.loggedIn,
      ).thenAnswer((_) => Future<bool>.value(false));
    });

    blocTest<AuthBloc, AuthState>(
      'initialize',
      build: () {
        return AuthBloc(
          authRepository: mockAuthRepository,
          preferenceRepository: mockPreferenceRepository,
          hackerNewsRepository: mockHackerNewsRepository,
          sembastRepository: mockSembastRepository,
        );
      },
      expect: () => <AuthState>[
        const AuthState.init().copyWith(status: Status.success),
      ],
      verify: (_) {
        verify(() => mockAuthRepository.loggedIn).called(2);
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
        return AuthBloc(
          authRepository: mockAuthRepository,
          preferenceRepository: mockPreferenceRepository,
          hackerNewsRepository: mockHackerNewsRepository,
          sembastRepository: mockSembastRepository,
        );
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

  group('Saved account', () {
    late StreamController<void> retries;

    setUp(() {
      reset(mockAuthRepository);
      reset(mockHackerNewsRepository);
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(() => mockAuthRepository.username).thenAnswer((_) async => id);
      retries = StreamController<void>();
    });

    AuthBloc buildBloc() {
      final AuthBloc bloc = AuthBloc(
        profileRetries: retries.stream,
        authRepository: mockAuthRepository,
        preferenceRepository: mockPreferenceRepository,
        hackerNewsRepository: mockHackerNewsRepository,
        sembastRepository: mockSembastRepository,
      );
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
        final AuthBloc bloc = buildBloc();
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
      final AuthBloc bloc = buildBloc();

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
      final AuthBloc bloc = buildBloc();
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

      final AuthBloc bloc = buildBloc();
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
      reset(mockPreferenceRepository);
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
        return AuthBloc(
          authRepository: mockAuthRepository,
          preferenceRepository: mockPreferenceRepository,
          hackerNewsRepository: mockHackerNewsRepository,
          sembastRepository: mockSembastRepository,
        );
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
          return AuthBloc(
            authRepository: mockAuthRepository,
            preferenceRepository: mockPreferenceRepository,
            hackerNewsRepository: mockHackerNewsRepository,
            sembastRepository: mockSembastRepository,
          );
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

  group('AuthVouch', () {
    final Comment deadComment = Comment.fromJson(const <String, dynamic>{
      'id': 42,
      'by': 'someone',
      'text': 'A dead comment',
      'dead': true,
    });

    AuthBloc buildBloc() => AuthBloc(
      authRepository: mockAuthRepository,
      preferenceRepository: mockPreferenceRepository,
      hackerNewsRepository: mockHackerNewsRepository,
      sembastRepository: mockSembastRepository,
    );

    Future<bool> vouch(AuthBloc bloc) {
      final Completer<bool> result = Completer<bool>();
      bloc.add(
        AuthVouch(
          item: deadComment,
          onResult: ({required bool success}) => result.complete(success),
        ),
      );
      return result.future;
    }

    setUp(() {
      reset(mockAuthRepository);
      when(
        () => mockAuthRepository.username,
      ).thenAnswer((_) async => 'username');
      when(
        () => mockHackerNewsRepository.fetchUser(id: 'username'),
      ).thenAnswer((_) async => tUser);
    });

    test('reports what Hacker News answered', () async {
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(
        () => mockAuthRepository.vouch(id: 42),
      ).thenAnswer((_) async => true);
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);
      await bloc.stream.firstWhere((AuthState state) => state.isLoggedIn);

      expect(await vouch(bloc), isTrue);

      when(
        () => mockAuthRepository.vouch(id: 42),
      ).thenAnswer((_) async => false);
      expect(await vouch(bloc), isFalse);
      verify(() => mockAuthRepository.vouch(id: 42)).called(2);
    });

    test('fails without asking Hacker News when logged out', () async {
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => false);
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);

      expect(await vouch(bloc), isFalse);
      verifyNever(() => mockAuthRepository.vouch(id: any(named: 'id')));
    });

    test('a failed request is reported, not thrown', () async {
      when(() => mockAuthRepository.loggedIn).thenAnswer((_) async => true);
      when(
        () => mockAuthRepository.vouch(id: 42),
      ).thenThrow(const SocketException('offline'));
      final AuthBloc bloc = buildBloc();
      addTearDown(bloc.close);
      await bloc.stream.firstWhere((AuthState state) => state.isLoggedIn);

      expect(await vouch(bloc), isFalse);
    });
  });
}
