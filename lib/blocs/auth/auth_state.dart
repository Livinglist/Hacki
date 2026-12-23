part of 'auth_bloc.dart';

class AuthState extends Equatable {
  const AuthState({
    required this.user,
    required this.isLoggedIn,
    required this.status,
    required this.agreedToEULA,
    this.isProfilePending = false,
  });

  const AuthState.init()
    : user = const User.empty(),
      isLoggedIn = false,
      isProfilePending = false,
      status = Status.success,
      agreedToEULA = false;

  final User user;
  final bool isLoggedIn;

  /// The saved account is signed in, but its public profile is still offline
  /// or loading. A successful lookup can also return an empty profile.
  final bool isProfilePending;
  final bool agreedToEULA;
  final Status status;

  String get username => user.id;

  AuthState copyWith({
    User? user,
    bool? isLoggedIn,
    bool? agreedToEULA,
    bool? isProfilePending,
    Status? status,
  }) {
    return AuthState(
      user: user ?? this.user,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      agreedToEULA: agreedToEULA ?? this.agreedToEULA,
      isProfilePending: isProfilePending ?? this.isProfilePending,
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
  ];
}
