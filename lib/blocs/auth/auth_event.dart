part of 'auth_bloc.dart';

abstract class AuthEvent extends Equatable {}

class AuthInitialize extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}

/// Requests the current account's public profile without starting a login.
///
/// A new request supersedes a pending lookup, for example when the device
/// reconnects after an offline launch.
class AuthLoadProfile extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}

class AuthLogin extends AuthEvent {
  AuthLogin({required this.username, required this.password});

  final String username;
  final String password;

  @override
  List<Object?> get props => <Object?>[username, password];

  @override
  bool get stringify => false;
}

/// Asks [AuthBloc] to verify the session returned by the Hacker News web form.
class AuthWebLogin extends AuthEvent {
  AuthWebLogin(this.cookie);

  /// The single `user` cookie pair. Keep it out of logs and [AuthState].
  final String cookie;

  @override
  List<Object?> get props => <Object?>[cookie];

  @override
  bool get stringify => false;
}

class AuthToggleAgreeToEULA extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}

class AuthFlag extends AuthEvent {
  AuthFlag({required this.item, this.unflag = false, this.onResult});

  final Item item;
  final bool unflag;
  final void Function({required bool success})? onResult;

  @override
  List<Object?> get props => <Object?>[item, unflag];
}

class AuthVouch extends AuthEvent {
  AuthVouch({required this.item, this.unvouch = false, this.onResult});

  final Item item;
  final bool unvouch;

  /// Reports whether the requested state was reached for the active account.
  final void Function({required bool success})? onResult;

  @override
  List<Object?> get props => <Object?>[item, unvouch];
}

/// Updates the active account's vouches from an already loaded thread.
class AuthThreadVouches extends AuthEvent {
  AuthThreadVouches(this.thread);

  final ThreadVouches thread;

  @override
  List<Object?> get props => <Object?>[thread];
}

class AuthLogout extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}
