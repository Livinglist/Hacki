import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';

part 'vote_state.dart';

class VoteCubit extends Cubit<VoteState> {
  VoteCubit({
    required Item item,
    required AuthBloc authBloc,
    bool shouldInitialize = true,
    AuthRepository? authRepository,
    PreferenceRepository? preferenceRepository,
  }) : _authBloc = authBloc,
       _authRepository = authRepository ?? locator.get<AuthRepository>(),
       _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       super(VoteState.init(item: item)) {
    if (shouldInitialize) {
      unawaited(init());
    }
  }

  final AuthBloc _authBloc;
  final AuthRepository _authRepository;
  final PreferenceRepository _preferenceRepository;
  static const int _karmaThreshold = 501;

  Future<void> init() async {
    final bool? vote = await _preferenceRepository.vote(
      submittedTo: state.item.id,
      from: _authBloc.state.username,
    );

    final Vote? parsedVote = vote == null
        ? null
        : vote
        ? Vote.up
        : Vote.down;

    emit(state.copyWith(vote: parsedVote));
  }

  /// Upvotes the item or cancels an existing upvote.
  ///
  /// With [cancelIfVoted] set to false, an existing upvote counts as success
  /// without sending another request.
  Future<bool> upvote({bool cancelIfVoted = true}) async {
    if (!_authBloc.state.isLoggedIn) {
      HapticFeedbackUtils.error();
      emit(state.copyWith(status: VoteStatus.failureNotLoggedIn));
      return false;
    }

    if (state.item.by == _authBloc.state.username) {
      HapticFeedbackUtils.error();
      emit(state.copyWith(status: VoteStatus.failureBeHumble));
      return false;
    }

    if (state.item.dead || state.item.deleted || state.item.by.isEmpty) {
      HapticFeedbackUtils.error();
      emit(state.copyWith(status: VoteStatus.failure));
      return false;
    }

    if (state.vote == Vote.up && !cancelIfVoted) return true;
    return _submitVote(Vote.up);
  }

  /// Downvotes the item or cancels an existing downvote.
  ///
  /// Both actions require at least [_karmaThreshold] karma. The caller can
  /// check [VoteState.status] for the result.
  Future<void> downvote() async {
    if (!_authBloc.state.isLoggedIn) {
      emit(state.copyWith(status: VoteStatus.failureNotLoggedIn));
      return;
    }

    if (state.item.by == _authBloc.state.username) {
      emit(state.copyWith(status: VoteStatus.failureBeHumble));
      return;
    }

    if (_authBloc.state.user.karma < _karmaThreshold) {
      HapticFeedbackUtils.error();
      emit(state.copyWith(status: VoteStatus.failureKarmaBelowThreshold));
      return;
    }

    await _submitVote(Vote.down);
  }

  /// Sends [vote] or its cancellation and saves the change on success.
  ///
  /// Returns true only if the cubit can still report success to the account
  /// that started the request. A rejected request leaves the saved vote intact.
  Future<bool> _submitVote(Vote vote) async {
    // Keep the local change tied to this account even if the user switches
    // accounts while the request is in flight.
    final String username = _authBloc.state.username;
    final int id = state.item.id;
    final bool cancel = state.vote == vote;
    final bool success = switch (vote) {
      Vote.up => await _authRepository.upvote(id: id, upvote: !cancel),
      Vote.down => await _authRepository.downvote(id: id, downvote: !cancel),
    };
    if (!success) {
      if (isClosed) return false;
      HapticFeedbackUtils.error();
      emit(state.copyWith(status: VoteStatus.failure));
      return false;
    }

    if (cancel) {
      await _preferenceRepository.removeVote(username: username, id: id);
    } else {
      await _preferenceRepository.addVote(
        username: username,
        id: id,
        vote: vote == Vote.up,
      );
    }
    if (isClosed || username != _authBloc.state.username) return false;
    emit(
      cancel
          ? state.copyWithVoteRemoved(status: VoteStatus.canceled)
          : state.copyWith(vote: vote, status: VoteStatus.submitted),
    );
    HapticFeedbackUtils.success();
    return true;
  }
}
