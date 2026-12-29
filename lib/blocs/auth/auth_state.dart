part of 'auth_bloc.dart';

/// The account and menu state visible to the UI, without credentials.
class AuthState extends Equatable {
  /// Associates the profile and saved item actions with one account.
  const AuthState({
    required this.user,
    required this.isLoggedIn,
    required this.status,
    required this.agreedToEULA,
    this.isProfilePending = false,
    this.flaggedItemIds = const <int>{},
    this.vouchedItemIds = const <int>{},
  });

  /// The signed-out state before Hacki checks for a saved account.
  const AuthState.init()
    : user = const User.empty(),
      isLoggedIn = false,
      isProfilePending = false,
      flaggedItemIds = const <int>{},
      vouchedItemIds = const <int>{},
      status = Status.success,
      agreedToEULA = false;

  /// The public profile, or just the username while details are unavailable.
  final User user;

  /// Whether Hacki has restored or signed in to a local account.
  ///
  /// The account can be available offline or while Hacker News requires a
  /// fresh session for a vote or reply.
  final bool isLoggedIn;

  /// Whether the public profile is loading or waiting for a retry.
  ///
  /// A successful lookup for a user with no public activity clears this flag.
  final bool isProfilePending;

  /// Items for which the active account can withdraw a saved flag.
  final Set<int> flaggedItemIds;

  /// This account's vouches from successful actions and signed-in threads,
  /// including items that have since been restored.
  final Set<int> vouchedItemIds;

  /// Whether the user has accepted the agreement in the login dialog.
  final bool agreedToEULA;

  /// The login or logout status, independent of public profile retries.
  final Status status;

  /// The account identifier used to scope preferences and thread updates.
  String get username => user.id;

  /// Preserves the current account's item actions unless replacements are
  /// supplied, for example when switching accounts.
  AuthState copyWith({
    User? user,
    bool? isLoggedIn,
    bool? agreedToEULA,
    bool? isProfilePending,
    Set<int>? flaggedItemIds,
    Set<int>? vouchedItemIds,
    Status? status,
  }) {
    return AuthState(
      user: user ?? this.user,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      agreedToEULA: agreedToEULA ?? this.agreedToEULA,
      isProfilePending: isProfilePending ?? this.isProfilePending,
      flaggedItemIds: flaggedItemIds ?? this.flaggedItemIds,
      vouchedItemIds: vouchedItemIds ?? this.vouchedItemIds,
      status: status ?? this.status,
    );
  }

  /// Includes profile readiness and item sets so menus update independently.
  @override
  List<Object?> get props => <Object?>[
    user,
    isLoggedIn,
    agreedToEULA,
    status,
    isProfilePending,
    flaggedItemIds,
    vouchedItemIds,
  ];
}
