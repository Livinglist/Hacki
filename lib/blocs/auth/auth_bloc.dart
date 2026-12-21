import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> with Loggable {
  AuthBloc({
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
    on<AuthLogin>(onLogin);
    on<AuthLogout>(onLogout);
    on<AuthToggleAgreeToEULA>(onToggleAgreeToEULA);
    on<AuthFlag>(onFlag);
    on<AuthVouch>(onVouch);
    add(AuthInitialize());
  }

  final AuthRepository _authRepository;
  final PreferenceRepository _preferenceRepository;
  final HackerNewsRepository _hackerNewsRepository;
  final SembastRepository _sembastRepository;

  Future<void> onInitialize(
    AuthInitialize event,
    Emitter<AuthState> emit,
  ) async {
    await _authRepository.loggedIn.then((bool loggedIn) async {
      if (loggedIn) {
        final String? username = await _authRepository.username;
        User? user = await _hackerNewsRepository.fetchUser(id: username!);

        /// According to Hacker News' API documentation,
        /// if user has no public activity (posting a comment or story),
        /// then it will not be available from the API.
        user ??= User.emptyWithId(username);

        logInfo('silently logged in as ${user.id}.');
        emit(
          state.copyWith(isLoggedIn: true, user: user, status: Status.success),
        );
      } else {
        logInfo('no previous session found.');
        emit(state.copyWith(isLoggedIn: false, status: Status.success));
      }
    });
  }

  Future<void> onToggleAgreeToEULA(
    AuthToggleAgreeToEULA event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(agreedToEULA: !state.agreedToEULA));
  }

  Future<void> onFlag(AuthFlag event, Emitter<AuthState> emit) async {
    if (state.isLoggedIn) {
      final bool flagged = event.item.dead;
      await _authRepository.flag(id: event.item.id, flag: !flagged);
    }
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
        agreedToEULA: false,
      ),
    );
    logInfo('user logged out');
  }

  @override
  String get logIdentifier => 'AuthBloc';
}
