import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class OnboardingView extends StatefulWidget {
  const OnboardingView({super.key});

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final PageController pageController = PageController();
  final Throttle throttle = Throttle(delay: _throttleDelay);

  static const Duration _throttleDelay = AppDurations.ms100;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.transparent,
        surfaceTintColor: Palette.transparent,
        elevation: Dimens.zero,
        leading: IconButton(
          icon: Icon(
            Icons.close,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: context.pop,
        ),
      ),
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      body: Stack(
        children: <Widget>[
          Positioned(
            top: Dimens.pt40,
            left: Dimens.zero,
            right: Dimens.zero,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.8,
              child: PageView(
                controller: pageController,
                scrollDirection: Axis.vertical,
                children: <Widget>[
                  _PageViewChild(
                    path: Constants.commentTileRightSlidePath,
                    description: 'Swipe right to reply, vote, and more.'.i18n,
                  ),
                  _PageViewChild(
                    path: Constants.commentTileLeftSlidePath,
                    description:
                        'Swipe left to view all ancestor '
                                'comments.'
                            .i18n,
                  ),
                  _PageViewChild(
                    path: Constants.commentTileTopTapPath,
                    description:
                        'Tap anywhere on a comment to '
                                'collapse it. Long press any link '
                                'to copy it.'
                            .i18n,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: MediaQuery.of(context).viewPadding.bottom + Dimens.pt24,
            left: Dimens.zero,
            right: Dimens.zero,
            child: ElevatedButton(
              onPressed: () {
                HapticFeedbackUtils.light();
                if (pageController.page! >= 2) {
                  context.pop();
                } else {
                  throttle.run(() {
                    pageController.nextPage(
                      duration: AppDurations.ms600,
                      curve: SpringCurve.underDamped,
                    );
                  });
                }
              },
              style: ElevatedButton.styleFrom(
                shape: const CircleBorder(),
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                padding: const EdgeInsets.all(Dimens.pt18),
                elevation: Dimens.pt12,
              ),
              child: Icon(
                Icons.arrow_drop_down_outlined,
                size: Dimens.pt48,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageViewChild extends StatelessWidget {
  const _PageViewChild({required this.path, required this.description});

  final String path;
  final String description;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Column(
      children: <Widget>[
        Material(
          elevation: Dimens.pt8,
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.5,
            child: Image.asset(path),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Dimens.pt24,
            vertical: Dimens.pt24,
          ),
          child: Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextDimens.pt16,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
