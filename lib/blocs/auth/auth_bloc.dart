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

/// Tracks the local account, its public profile and its item actions.
class AuthBloc extends Bloc<AuthEvent, AuthState> with Loggable {
  /// Restores the saved account and listens for profile retries and vouches.
  ///
  /// Without [threadVouches], only local actions update the saved vouches.
  AuthBloc({
    Stream<void>? profileRetries,
    Stream<ThreadVouches>? threadVouches,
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
    on<AuthThreadVouches>(onThreadVouches);
    _vouchSubscription = threadVouches?.listen((ThreadVouches thread) {
      add(AuthThreadVouches(thread));
    });
    _retrySubscription = (profileRetries ?? _profileRetries()).listen((_) {
      if (state.isProfilePending) add(AuthLoadProfile());
    });
    add(AuthInitialize());
  }

  /// Manages credentials and sends authenticated item actions to Hacker News.
  final AuthRepository _authRepository;

  /// Stores flags and vouches separately for each username.
  final PreferenceRepository _preferenceRepository;

  /// Loads public profile details independently of the login session.
  final HackerNewsRepository _hackerNewsRepository;

  /// Holds cached comments that must be cleared on logout.
  final SembastRepository _sembastRepository;

  /// Retries a pending public profile lookup without refreshing the session.
  late final StreamSubscription<void> _retrySubscription;

  /// Listens for vouch changes inferred from signed-in thread pages.
  ///
  /// [onThreadVouches] updates the active account's item menus using pages
  /// Hacki already fetched. [close] cancels the listener.
  late final StreamSubscription<ThreadVouches>? _vouchSubscription;

  /// Identifies the current login even if the user logs out and back in
  /// with the same username while a vouch is pending.
  int _accountVersion = 0;

  /// Signals when connectivity returns or the app resumes after launch.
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

  /// Stops both listeners before they can send events to a closed bloc.
  @override
  Future<void> close() async {
    await _vouchSubscription?.cancel();
    await _retrySubscription.cancel();
    await super.close();
  }

  /// Restores the account and item menus from storage without logging in.
  ///
  /// A login or logout during the read takes precedence over the saved state.
  Future<void> onInitialize(
    AuthInitialize event,
    Emitter<AuthState> emit,
  ) async {
    final int version = _accountVersion;
    final String? username = await _authRepository.loggedIn
        ? await _authRepository.username
        : null;
    if (isClosed || emit.isDone || version != _accountVersion) return;

    if (username == null) {
      if (state.isLoggedIn) _accountVersion++;
      logInfo('no previous session found.');
      emit(const AuthState.init().copyWith(agreedToEULA: state.agreedToEULA));
      return;
    }

    // Restore the saved account before requesting its public profile.
    // The request can stall or fail when the app starts offline.
    if (!state.isLoggedIn || state.username != username) {
      final Set<int> flags = await _loadFlags(username);
      final Set<int> vouches = await _loadVouches(username);
      if (isClosed || emit.isDone || version != _accountVersion) return;
      _accountVersion++;
      emit(
        state.copyWith(
          user: User.emptyWithId(username),
          flaggedItemIds: flags,
          vouchedItemIds: vouches,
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

  /// Toggles acceptance of the user agreement in the login dialog.
  Future<void> onToggleAgreeToEULA(
    AuthToggleAgreeToEULA event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(agreedToEULA: !state.agreedToEULA));
  }

  /// Restores flags for [username] without blocking login on a read error.
  Future<Set<int>> _loadFlags(String username) async {
    try {
      return await _preferenceRepository.flaggedItemIds(username);
    } on Exception catch (error) {
      logError('failed to load flags: ${error.runtimeType}');
      return const <int>{};
    }
  }

  /// Updates the account's flags once Hacker News confirms the change.
  ///
  /// The user can still withdraw a saved flag after the item dies.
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

  /// Restores vouches for [username], falling back to an empty set on error.
  Future<Set<int>> _loadVouches(String username) async {
    try {
      return await _preferenceRepository.vouchedItemIds(username);
    } on Exception catch (error) {
      logError('failed to load vouches: ${error.runtimeType}');
      return const <int>{};
    }
  }

  /// Applies a vouch or withdrawal only while the same account stays active.
  Future<void> onVouch(AuthVouch event, Emitter<AuthState> emit) async {
    final int id = event.item.id;
    // A vouch can be withdrawn even after it helped restore the item.
    final bool removingSavedVouch =
        event.unvouch && state.vouchedItemIds.contains(id);
    if (!state.isLoggedIn ||
        id <= 0 ||
        event.item.deleted ||
        (!event.item.dead && !removingSavedVouch)) {
      event.onResult?.call(success: false);
      return;
    }

    final int version = _accountVersion;

    // The user can log out during either the request or the preference write.
    bool isCurrent() =>
        !emit.isDone && state.isLoggedIn && version == _accountVersion;
    bool success = false;
    try {
      success = await _authRepository.vouch(id: id, unvouch: event.unvouch);
    } on Object catch (error) {
      logError('failed to update vouch on $id: ${error.runtimeType}');
    }
    if (success && isCurrent()) {
      await _updateVouches(<int, bool>{id: !event.unvouch}, emit);
    }
    event.onResult?.call(success: success && isCurrent());
  }

  /// Merges the page's vouch states only if its reader is still signed in.
  Future<void> onThreadVouches(
    AuthThreadVouches event,
    Emitter<AuthState> emit,
  ) async {
    if (!state.isLoggedIn || state.username != event.thread.username) return;
    await _updateVouches(event.thread.vouched, emit);
  }

  /// Adds or removes only the IDs explicitly listed in [changes].
  ///
  /// A missing link says nothing about the user's vouch. Keep other IDs
  /// intact and skip the preference write if the menu state hasn't changed.
  Future<void> _updateVouches(
    Map<int, bool> changes,
    Emitter<AuthState> emit,
  ) async {
    final String username = state.username;
    final Set<int> ids = <int>{...state.vouchedItemIds};
    bool changed = false;
    for (final MapEntry<int, bool> entry in changes.entries) {
      if (entry.value ? ids.add(entry.key) : ids.remove(entry.key)) {
        changed = true;
      }
    }
    if (!changed) return;
    emit(state.copyWith(vouchedItemIds: ids));
    try {
      await _preferenceRepository.updateVouchedItemIds(username, ids);
    } on Exception catch (error) {
      logError('failed to save vouches: ${error.runtimeType}');
    }
  }

  /// Usernames for which the UI should offer an interactive login.
  ///
  /// The user decides whether to retry the action after signing in.
  Stream<String> get loginRequired => _authRepository.loginRequired;

  /// Verifies the web session before loading the profile, flags and vouches.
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

  /// Signs in with the native form unless another login is in progress.
  Future<void> onLogin(AuthLogin event, Emitter<AuthState> emit) async {
    if (state.status.isLoading) return;
    emit(state.copyWith(status: Status.inProgress));

    final bool successful = await _authRepository.login(
      username: event.username,
      password: event.password,
    );

    await _finishLogin(successful ? event.username : null, emit);
  }

  /// Completes either login flow with the verified [username].
  ///
  /// A null username signals login failure. A failed public profile lookup
  /// leaves the account signed in so [onLoadProfile] can retry later.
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
    // Reauthentication can finish before the latest vouches reach storage.
    final bool sameAccount = state.isLoggedIn && state.username == username;
    final Set<int> vouches = sameAccount
        ? state.vouchedItemIds
        : await _loadVouches(username);
    if (emit.isDone || !state.status.isLoading) return;
    if (!sameAccount) _accountVersion++;
    emit(
      state.copyWith(
        user: user ?? User.emptyWithId(username),
        flaggedItemIds: flags,
        vouchedItemIds: vouches,
        isLoggedIn: true,
        isProfilePending: pending,
        status: Status.success,
      ),
    );
  }

  /// Clears credentials, cached comments and the active account's UI state.
  ///
  /// Saved flags and vouches remain available for the next login.
  Future<void> onLogout(AuthLogout event, Emitter<AuthState> emit) async {
    _accountVersion++;
    await _authRepository.logout();
    await _preferenceRepository.updateUnreadCommentsIds(<int>[]);
    await _sembastRepository.deleteCachedComments();
    emit(
      state.copyWith(
        user: const User.empty(),
        status: Status.success,
        flaggedItemIds: const <int>{},
        vouchedItemIds: const <int>{},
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

/// Provides profile updates to consumers that can skip item menu changes.
extension AuthProfileStream on AuthBloc {
  /// Profile and sign-in changes that can trigger account-specific requests.
  ///
  /// Updating a flag or vouch should not reload the user's submissions.
  Stream<AuthState> get profileReadyStream => stream
      .where((AuthState state) => !state.isProfilePending)
      .distinct(
        (AuthState previous, AuthState current) =>
            previous.user == current.user &&
            previous.isLoggedIn == current.isLoggedIn,
      );
}
