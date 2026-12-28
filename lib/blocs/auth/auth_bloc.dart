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
    on<AuthLoadProfile>(onLoadProfile, transformer: restartable());
    on<AuthLogin>(onLogin);
    on<AuthWebLogin>(onWebLogin);
    on<AuthLogout>(onLogout);
    on<AuthToggleAgreeToEULA>(onToggleAgreeToEULA);
    on<AuthFlag>(onFlag);
    on<AuthVouch>(onVouch);
    _retrySubscription = (profileRetries ?? _profileRetries()).listen((_) {
      if (state.isProfilePending) add(AuthLoadProfile());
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
      final Set<int> flags = await _loadFlags(username);
      if (isClosed || emit.isDone) return;
      emit(
        state.copyWith(
          user: User.emptyWithId(username),
          flaggedItemIds: flags,
          isLoggedIn: true,
          isProfilePending: true,
          status: Status.success,
        ),
      );
    }
    add(AuthLoadProfile());
  }

  /// Loads the public profile for the account active when [event] arrived.
  ///
  /// A failed lookup leaves a pending profile available for retry. A successful
  /// lookup with no public activity completes with just the username. Results
  /// arriving after logout or a switch to another account are ignored.
  Future<void> onLoadProfile(
    AuthLoadProfile event,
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

  Future<Set<int>> _loadFlags(String username) async {
    try {
      return await _preferenceRepository.flaggedItemIds(username);
    } on Exception catch (error) {
      logError('failed to load flags: ${error.runtimeType}');
      return const <int>{};
    }
  }

  Future<void> onFlag(AuthFlag event, Emitter<AuthState> emit) async {
    bool success = false;

    final bool removingSavedFlag =
        event.unflag && state.flaggedItemIds.contains(event.item.id);
    if (state.isLoggedIn &&
        !event.item.deleted &&
        (!event.item.dead || removingSavedFlag)) {
      final String username = state.username;
      final int id = event.item.id;
      try {
        success = await _authRepository.flag(id: id, unflag: event.unflag);
      } on Object catch (e) {
        logError('failed to update flag on $id: ${e.runtimeType}');
      }

      if (success && state.username == username && !emit.isDone) {
        final Set<int> flags = <int>{...state.flaggedItemIds};
        if (event.unflag) {
          flags.remove(id);
        } else {
          flags.add(id);
        }
        emit(state.copyWith(flaggedItemIds: flags));
        try {
          await _preferenceRepository.updateFlaggedItemIds(username, flags);
        } on Exception catch (error) {
          logError('failed to save flags: ${error.runtimeType}');
        }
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

  /// Usernames for which the UI should offer an interactive login.
  ///
  /// The user decides whether to retry the action after signing in.
  Stream<String> get loginRequired => _authRepository.loginRequired;

  /// Verifies the web session before loading the user's profile and flags.
  ///
  /// When an action requires a fresh session, only the current account can
  /// complete the login. A mismatch leaves the existing account selected.
  Future<void> onWebLogin(AuthWebLogin event, Emitter<AuthState> emit) async {
    if (state.status.isLoading) return;
    emit(state.copyWith(status: Status.inProgress));
    final String? username = await _authRepository.loginWithCookie(
      event.cookie,
      expectedUser: state.isLoggedIn ? state.username : null,
    );
    await _finishLogin(username, emit);
  }

  Future<void> onLogin(AuthLogin event, Emitter<AuthState> emit) async {
    if (state.status.isLoading) return;
    emit(state.copyWith(status: Status.inProgress));

    final bool successful = await _authRepository.login(
      username: event.username,
      password: event.password,
    );

    await _finishLogin(successful ? event.username : null, emit);
  }

  Future<void> _finishLogin(String? username, Emitter<AuthState> emit) async {
    if (!state.status.isLoading) return;
    if (username == null) {
      emit(state.copyWith(status: Status.failure));
      return;
    }

    User? user;
    bool pending = false;
    try {
      user = await _hackerNewsRepository.fetchUser(id: username);
    } on Exception catch (error) {
      logInfo('could not load the profile: ${error.runtimeType}');
      pending = true;
    }
    final Set<int> flags = await _loadFlags(username);
    if (emit.isDone || !state.status.isLoading) return;
    emit(
      state.copyWith(
        user: user ?? User.emptyWithId(username),
        flaggedItemIds: flags,
        isLoggedIn: true,
        isProfilePending: pending,
        status: Status.success,
      ),
    );
  }

  Future<void> onLogout(AuthLogout event, Emitter<AuthState> emit) async {
    await _authRepository.logout();
    await _preferenceRepository.updateUnreadCommentsIds(<int>[]);
    await _sembastRepository.deleteCachedComments();
    emit(
      state.copyWith(
        user: const User.empty(),
        status: Status.success,
        flaggedItemIds: const <int>{},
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
  /// Profile and sign-in changes that can trigger account-specific requests.
  ///
  /// Updating a flag should not reload the user's submissions.
  Stream<AuthState> get profileReadyStream => stream
      .where((AuthState state) => !state.isProfilePending)
      .distinct(
        (AuthState previous, AuthState current) =>
            previous.user == current.user &&
            previous.isLoggedIn == current.isLoggedIn,
      );
}
