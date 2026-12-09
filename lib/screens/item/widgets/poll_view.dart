import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/blocs/auth/auth_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class PollView extends StatefulWidget {
  const PollView({super.key});

  @override
  State<PollView> createState() => _PollViewState();
}

class _PollViewState extends State<PollView> with ItemActionMixin {
  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<PollCubit, PollState>(
      builder: (BuildContext context, PollState state) {
        L10n.watch(context);
        return Column(
          children: <Widget>[
            if (state.status == Status.inProgress) ...<Widget>[
              const LinearProgressIndicator(),
              const SizedBox(height: Dimens.pt24),
            ] else ...<Widget>[
              Row(
                children: <Widget>[
                  const SizedBox(width: Dimens.pt24),
                  Text(
                    'Total votes: {count}'.i18nWith(<String, Object>{
                      'count': state.totalVotes,
                    }),
                    style: const TextStyle(fontSize: TextDimens.pt14),
                  ),
                ],
              ),
              const SizedBox(height: Dimens.pt12),
            ],
            for (final PollOption option in state.pollOptions)
              FadeIn(
                child: BlocProvider<VoteCubit>(
                  create: (BuildContext context) => VoteCubit(
                    item: option,
                    authBloc: context.read<AuthBloc>(),
                  ),
                  child: BlocConsumer<VoteCubit, VoteState>(
                    listenWhen: (VoteState previous, VoteState current) {
                      return previous.status != current.status;
                    },
                    listener: (BuildContext context, VoteState voteState) {
                      ScaffoldMessenger.of(context).clearSnackBars();
                      if (voteState.status == VoteStatus.submitted) {
                        showSnackBar(content: SnackBarMessages.voteSubmitted);
                      } else if (voteState.status == VoteStatus.canceled) {
                        showSnackBar(content: SnackBarMessages.voteCanceled);
                      } else if (voteState.status == VoteStatus.failure) {
                        showErrorSnackBar();
                      } else if (voteState.status ==
                          VoteStatus.failureKarmaBelowThreshold) {
                        showSnackBar(content: SnackBarMessages.karmalyBroke);
                      } else if (voteState.status ==
                          VoteStatus.failureNotLoggedIn) {
                        showSnackBar(
                          content: SnackBarMessages.notLoggedInNoVoting,
                          persist: false,
                          action: onLoginTapped,
                          label: 'Log in'.i18n,
                        );
                      } else if (voteState.status ==
                          VoteStatus.failureBeHumble) {
                        showSnackBar(
                          content: SnackBarMessages.noVotingOnYourOwnComment,
                        );
                      }
                    },
                    builder: (BuildContext context, VoteState voteState) {
                      L10n.watch(context);
                      return Padding(
                        padding: const EdgeInsets.only(
                          left: Dimens.pt12,
                          right: Dimens.pt24,
                          bottom: Dimens.pt4,
                        ),
                        child: Row(
                          children: <Widget>[
                            IconButton(
                              onPressed: () {
                                HapticFeedbackUtils.light();
                                context.read<VoteCubit>().upvote();
                              },
                              icon: Icon(
                                Icons.arrow_drop_up,
                                color: voteState.vote == Vote.up
                                    ? Theme.of(context).colorScheme.primary
                                    : Palette.grey,
                                size: TextDimens.pt36,
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(option.text),
                                  Text(
                                    '{count, plural, one{{count} '
                                            'vote} other{{count} votes}}'
                                        .i18nWith(<String, Object>{
                                          'count': option.score,
                                        }),
                                    style: const TextStyle(
                                      color: Palette.grey,
                                      fontSize: TextDimens.pt12,
                                    ),
                                  ),
                                  const SizedBox(height: Dimens.pt4),
                                  LinearProgressIndicator(
                                    value: option.ratio,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
