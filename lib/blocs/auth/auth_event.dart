part of 'auth_bloc.dart';

abstract class AuthEvent extends Equatable {}

/// Restores the saved account before fetching its public profile.
class AuthInitialize extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}

/// Requests the current account's public profile without starting a login.
///
/// A new request supersedes a pending lookup, for example when the device
/// reconnects after an offline launch.
class AuthLoadProfile extends AuthEvent {
  /// The bloc chooses the active account when handling this event.
  @override
  List<Object?> get props => <Object?>[];
}

/// Submits credentials from Hacki's native login dialog.
class AuthLogin extends AuthEvent {
  AuthLogin({required this.username, required this.password});

  /// The Hacker News account to sign in to.
  final String username;

  /// The password to save only after Hacker News accepts the login.
  final String password;

  /// Distinguishes a retry with a corrected password.
  @override
  List<Object?> get props => <Object?>[username, password];

  /// Keeps the password out of event descriptions.
  @override
  bool get stringify => false;
}

/// Asks [AuthBloc] to verify the session returned by the Hacker News web form.
class AuthWebLogin extends AuthEvent {
  /// Passes the session to the bloc for verification before saving it.
  AuthWebLogin(this.cookie);

  /// The single `user` cookie pair. Keep it out of logs and [AuthState].
  final String cookie;

  /// Distinguishes sessions even when they belong to the same user.
  @override
  List<Object?> get props => <Object?>[cookie];

  /// Prevents Equatable from printing the session cookie.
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

/// Requests a specific vouch action chosen from the item menu.
class AuthVouch extends AuthEvent {
  /// Defaults to adding a vouch unless the user chose to withdraw one.
  AuthVouch({required this.item, this.unvouch = false, this.onResult});

  /// The story or comment whose eligibility the bloc checks.
  final Item item;

  /// Whether to withdraw a previous vouch, even if the item is live again.
  final bool unvouch;

  /// Reports whether the requested state was reached for the active account.
  final void Function({required bool success})? onResult;

  /// Distinguishes opposite actions on the same item regardless of callback.
  @override
  List<Object?> get props => <Object?>[item, unvouch];
}

/// Updates the active account's vouches from an already loaded thread.
class AuthThreadVouches extends AuthEvent {
  /// Keeps the page's username with its vouches until the bloc handles them.
  AuthThreadVouches(this.thread);

  /// The account and item states inferred from explicit action links.
  final ThreadVouches thread;

  /// Includes the account so two users' observations stay distinct.
  @override
  List<Object?> get props => <Object?>[thread];
}

class AuthLogout extends AuthEvent {
  @override
  List<Object?> get props => <Object?>[];
}
