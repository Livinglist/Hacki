import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:async/async.dart' show StreamGroup;
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/app_lifecycle_service.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> with Loggable {
  AuthBloc({
    Stream<void>? profileRetries,
    AuthRepository? authRepository,
    PreferenceRepository? preferenceRepository,
    HackerNewsRepository? hackerNewsRepository,
    SembastRepository? sembastRepository,
  }) : _authRepository = authRepository ?? locator.get<AuthRepository>(),
       _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       _hackerNewsRepository =
           hackerNewsRepository ?? locator.get<HackerNewsRepository>(),
       _sembastRepository =
           sembastRepository ?? locator.get<SembastRepository>(),
       super(const AuthState.init()) {
    on<AuthInitialize>(onInitialize);
    on<_AuthLoadProfile>(_onLoadProfile, transformer: restartable());
    on<AuthLogin>(onLogin);
    on<AuthLogout>(onLogout);
    on<AuthToggleAgreeToEULA>(onToggleAgreeToEULA);
    on<AuthFlag>(onFlag);
    on<AuthVouch>(onVouch);
    _retrySubscription = (profileRetries ?? _profileRetries()).listen((_) {
      if (state.isProfilePending) add(_AuthLoadProfile());
    });
    add(AuthInitialize());
  }

  final AuthRepository _authRepository;
  final PreferenceRepository _preferenceRepository;
  final HackerNewsRepository _hackerNewsRepository;
  final SembastRepository _sembastRepository;
  late final StreamSubscription<void> _retrySubscription;

  static Stream<void> _profileRetries() => StreamGroup.merge(<Stream<void>>[
    // Both platforms send the current status on subscription.
    // AuthInitialize already starts the first profile request.
    Connectivity().onConnectivityChanged
        .skip(1)
        .where(
          (List<ConnectivityResult> results) => results.any(
            (ConnectivityResult result) => result != ConnectivityResult.none,
          ),
        ),
    // Android can miss connectivity changes while backgrounded.
    locator.get<AppLifecycleService>().stream.where(
      (AppLifecycleState state) => state == AppLifecycleState.resumed,
    ),
  ]);

  @override
  Future<void> close() async {
    await _retrySubscription.cancel();
    await super.close();
  }

  Future<void> onInitialize(
    AuthInitialize event,
    Emitter<AuthState> emit,
  ) async {
    final String? username = await _authRepository.loggedIn
        ? await _authRepository.username
        : null;
    if (isClosed || emit.isDone) return;

    if (username == null) {
      logInfo('no previous session found.');
      emit(const AuthState.init().copyWith(agreedToEULA: state.agreedToEULA));
      return;
    }

    // Restore the saved account before requesting its public profile.
    // The request can stall or fail when the app starts offline.
    if (!state.isLoggedIn || state.username != username) {
      emit(
        state.copyWith(
          user: User.emptyWithId(username),
          isLoggedIn: true,
          isProfilePending: true,
          status: Status.success,
        ),
      );
    }
    add(_AuthLoadProfile());
  }

  Future<void> _onLoadProfile(
    _AuthLoadProfile event,
    Emitter<AuthState> emit,
  ) async {
    if (!state.isLoggedIn) return;
    final String username = state.username;
    final User? user;
    try {
      user = await _hackerNewsRepository.fetchUser(id: username);
    } on Exception catch (error) {
      logInfo('could not load the saved profile: ${error.runtimeType}');
      return;
    }

    if (emit.isDone || !state.isLoggedIn || state.username != username) return;

    // Hacker News returns null for users with no public activity.
    emit(
      state.copyWith(
        user: user ?? User.emptyWithId(username),
        isProfilePending: false,
      ),
    );
  }

  Future<void> onToggleAgreeToEULA(
    AuthToggleAgreeToEULA event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(agreedToEULA: !state.agreedToEULA));
  }

  Future<void> onFlag(AuthFlag event, Emitter<AuthState> emit) async {
    bool success = false;

    if (state.isLoggedIn && !event.item.dead && !event.item.deleted) {
      try {
        success = await _authRepository.flag(id: event.item.id);
      } on Object catch (e) {
        logError('failed to flag ${event.item.id}: ${e.runtimeType}');
      }
    }

    event.onResult?.call(success: success);
  }

  Future<void> onVouch(AuthVouch event, Emitter<AuthState> emit) async {
    bool success = false;

    if (state.isLoggedIn) {
      try {
        success = await _authRepository.vouch(id: event.item.id);
      } on Object catch (e) {
        logError('failed to vouch for ${event.item.id}: ${e.runtimeType}');
      }
    }

    event.onResult?.call(success: success);
  }

  Future<void> onLogin(AuthLogin event, Emitter<AuthState> emit) async {
    emit(state.copyWith(status: Status.inProgress));

    final bool successful = await _authRepository.login(
      username: event.username,
      password: event.password,
    );

    if (successful) {
      final User? user = await _hackerNewsRepository.fetchUser(
        id: event.username,
      );
      logInfo('user logged in as ${user?.id}.');
      emit(
        state.copyWith(
          user: user ?? User.emptyWithId(event.username),
          isLoggedIn: true,
          isProfilePending: false,
          status: Status.success,
        ),
      );
    } else {
      emit(state.copyWith(status: Status.failure));
    }
  }

  Future<void> onLogout(AuthLogout event, Emitter<AuthState> emit) async {
    await _authRepository.logout();
    await _preferenceRepository.updateUnreadCommentsIds(<int>[]);
    await _sembastRepository.deleteCachedComments();
    emit(
      state.copyWith(
        user: const User.empty(),
        isLoggedIn: false,
        isProfilePending: false,
        agreedToEULA: false,
      ),
    );
    logInfo('user logged out');
  }

  @override
  String get logIdentifier => 'AuthBloc';
}

extension AuthProfileStream on AuthBloc {
  /// Defer account-specific network requests until the profile is available.
  Stream<AuthState> get profileReadyStream =>
      stream.where((AuthState state) => !state.isProfilePending);
}
