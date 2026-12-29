import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _MockAuthBloc extends Mock implements AuthBloc {}

/// Checks that the displayed and stored vote follow the server's result.
void main() {
  // Stub the server and local vote separately to catch premature writes.
  late MockAuthRepository repository;
  late MockPreferenceRepository preferences;
  late VoteCubit cubit;

  setUp(() {
    final bool enabled = HapticFeedbackUtils.enabled;
    HapticFeedbackUtils.enabled = false;
    addTearDown(() => HapticFeedbackUtils.enabled = enabled);
    final _MockAuthBloc auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(
      const AuthState.init().copyWith(
        isLoggedIn: true,
        user: User.fromJson(const <String, dynamic>{
          'id': 'alice',
          'karma': 501,
        }),
      ),
    );
    repository = MockAuthRepository();
    preferences = MockPreferenceRepository();
    cubit = VoteCubit(
      authBloc: auth,
      item: Comment.fromJson(const <String, dynamic>{'id': 1, 'by': 'bob'}),
      authRepository: repository,
      preferenceRepository: preferences,
      shouldInitialize: false,
    );
    addTearDown(cubit.close);
  });

  for (final Vote vote in Vote.values) {
    test('keeps the ${vote.name}vote when Hacker News rejects undo', () async {
      when(
        () => preferences.vote(submittedTo: 1, from: 'alice'),
      ).thenAnswer((_) async => vote == Vote.up);
      await cubit.init();

      if (vote == Vote.up) {
        when(
          () => repository.upvote(id: 1, upvote: false),
        ).thenAnswer((_) async => false);
        expect(await cubit.upvote(), isFalse);
      } else {
        when(
          () => repository.downvote(id: 1, downvote: false),
        ).thenAnswer((_) async => false);
        await cubit.downvote();
      }

      expect(cubit.state.status, VoteStatus.failure);
      expect(cubit.state.vote, vote);
      verifyNever(() => preferences.removeVote(username: 'alice', id: 1));
    });
  }

  test('a failed downvote does not replace the saved upvote', () async {
    when(
      () => preferences.vote(submittedTo: 1, from: 'alice'),
    ).thenAnswer((_) async => true);
    await cubit.init();
    when(
      () => repository.downvote(id: 1, downvote: true),
    ).thenAnswer((_) async => false);

    await cubit.downvote();

    expect(cubit.state.status, VoteStatus.failure);
    expect(cubit.state.vote, Vote.up);
    verifyNever(
      () => preferences.addVote(username: 'alice', id: 1, vote: false),
    );
  });

  test(
    'saves and removes a vote when Hacker News accepts both actions',
    () async {
      when(
        () => repository.upvote(id: 1, upvote: any(named: 'upvote')),
      ).thenAnswer((_) async => true);
      when(
        () => preferences.addVote(username: 'alice', id: 1, vote: true),
      ).thenAnswer((_) async {});
      when(
        () => preferences.removeVote(username: 'alice', id: 1),
      ).thenAnswer((_) async {});

      expect(await cubit.upvote(), isTrue);
      expect(cubit.state.status, VoteStatus.submitted);
      expect(cubit.state.vote, Vote.up);
      expect(await cubit.upvote(), isTrue);
      expect(cubit.state.status, VoteStatus.canceled);
      expect(cubit.state.vote, isNull);
      verifyInOrder(<void Function()>[
        () => repository.upvote(id: 1, upvote: true),
        () => preferences.addVote(username: 'alice', id: 1, vote: true),
        () => repository.upvote(id: 1, upvote: false),
        () => preferences.removeVote(username: 'alice', id: 1),
      ]);
    },
  );
}
