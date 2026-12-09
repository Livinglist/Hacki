import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart' show ReminderCubit, ReminderState;
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class CountdownReminder extends StatefulWidget {
  const CountdownReminder({super.key});

  @override
  State<CountdownReminder> createState() => _CountDownReminderState();
}

class _CountDownReminderState extends State<CountdownReminder>
    with SingleTickerProviderStateMixin, ItemActionMixin {
  late final AnimationController animationController;
  late final Animation<double> progressAnimation;
  late final Animation<double> opacityAnimation;
  final Tween<double> progress = Tween<double>(begin: 0, end: 1);
  final Tween<double> opacity = Tween<double>(begin: 1, end: 0);

  bool isVisible = false;

  static const Duration countdownDuration = AppDurations.tenSeconds;
  static const Duration visibilityCountdownDuration = AppDurations.threeSeconds;

  @override
  void initState() {
    animationController =
        AnimationController(vsync: this, duration: countdownDuration)
          ..addStatusListener((AnimationStatus status) {
            if (status == AnimationStatus.completed) {
              setState(() {
                isVisible = false;
              });

              context.read<ReminderCubit>().onDismiss();
            }
          });

    progressAnimation = progress.animate(
      CurvedAnimation(
        parent: animationController,
        curve: const Interval(0, 0.8),
      ),
    );
    opacityAnimation = opacity.animate(
      CurvedAnimation(
        parent: animationController,
        curve: const Interval(0.8, 1, curve: Curves.ease),
      ),
    );

    super.initState();

    Future<void>.delayed(visibilityCountdownDuration, () {
      if (mounted) {
        setState(() {
          isVisible = true;
        });
        animationController.forward();
      }
    });
  }

  @override
  void dispose() {
    animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<ReminderCubit, ReminderState>(
      builder: (BuildContext context, ReminderState state) {
        L10n.watch(context);
        return Visibility(
          visible: isVisible && !state.hasShown && state.storyId != null,
          child: AnimatedBuilder(
            animation: animationController,
            child: FadeIn(
              child: Material(
                color: Theme.of(context).colorScheme.primary,
                clipBehavior: Clip.hardEdge,
                borderRadius: const BorderRadius.all(
                  Radius.circular(Dimens.pt4),
                ),
                child: InkWell(
                  onTap: () {
                    if (state.storyId != null) {
                      locator
                          .get<HackerNewsRepository>()
                          .fetchStory(id: state.storyId!)
                          .then((Story? story) {
                            if (story == null) {
                              showErrorSnackBar();
                              return;
                            }
                            final ItemScreenArgs args = ItemScreenArgs(
                              item: story,
                            );
                            goToItemScreen(args: args);

                            if (context.mounted) {
                              context
                                  .read<ReminderCubit>()
                                  .removeLastReadStoryId();
                            }
                          });
                    }

                    context.read<ReminderCubit>().onDismiss();
                  },
                  child: Column(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(
                          left: Dimens.pt12,
                          top: Dimens.pt10,
                          right: Dimens.pt10,
                        ),
                        child: Row(
                          children: <Widget>[
                            Text(
                              'Pick up where you left off'.i18n,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontSize: TextDimens.pt12,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.arrow_forward_ios,
                              size: TextDimens.pt12,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      AnimatedBuilder(
                        animation: animationController,
                        builder: (BuildContext context, Widget? child) {
                          L10n.watch(context);
                          return LinearProgressIndicator(
                            value: progressAnimation.value,
                            minHeight: Dimens.pt4,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            color: Theme.of(
                              context,
                            ).colorScheme.onPrimary.withAlpha(140),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            builder: (BuildContext context, Widget? child) {
              L10n.watch(context);
              return Opacity(opacity: opacityAnimation.value, child: child);
            },
          ),
        );
      },
    );
  }
}
