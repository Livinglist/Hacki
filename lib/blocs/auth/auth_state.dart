part of 'auth_bloc.dart';

class AuthState extends Equatable {
  const AuthState({
    required this.user,
    required this.isLoggedIn,
    required this.status,
    required this.agreedToEULA,
    this.isProfilePending = false,
    this.flaggedItemIds = const <int>{},
  });

  const AuthState.init()
    : user = const User.empty(),
      isLoggedIn = false,
      isProfilePending = false,
      flaggedItemIds = const <int>{},
      status = Status.success,
      agreedToEULA = false;

  final User user;

  /// Whether Hacki has restored or signed in to a local account.
  ///
  /// The account can be available offline or while Hacker News requires a
  /// fresh session for a vote or reply.
  final bool isLoggedIn;

  /// The saved account is signed in, but its public profile is still offline
  /// or loading. A successful lookup can also return an empty profile.
  final bool isProfilePending;
  final Set<int> flaggedItemIds;
  final bool agreedToEULA;
  final Status status;

  String get username => user.id;

  AuthState copyWith({
    User? user,
    bool? isLoggedIn,
    bool? agreedToEULA,
    bool? isProfilePending,
    Set<int>? flaggedItemIds,
    Status? status,
  }) {
    return AuthState(
      user: user ?? this.user,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      agreedToEULA: agreedToEULA ?? this.agreedToEULA,
      isProfilePending: isProfilePending ?? this.isProfilePending,
      flaggedItemIds: flaggedItemIds ?? this.flaggedItemIds,
      status: status ?? this.status,
    );
  }

  @override
  List<Object?> get props => <Object?>[
    user,
    isLoggedIn,
    agreedToEULA,
    status,
    isProfilePending,
    flaggedItemIds,
  ];
}
