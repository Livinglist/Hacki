import 'package:badges/badges.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart' hide Badge;

/// The active list labels and Profile shortcut for the current home pages.
class CustomTabBar extends StatelessWidget {
  const CustomTabBar({
    required this.tabController,
    required this.tabs,
    super.key,
  });

  final TabController tabController;
  final List<StoryType> tabs;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tabController,
      builder: (BuildContext context, Widget? child) {
        final int currentIndex = tabController.index;
        final bool profileSelected = currentIndex == tabs.length;
        final PreferenceState preferences = context
            .read<PreferenceCubit>()
            .state;
        final bool hnTheme = preferences.isHackerNewsThemeEnabled;
        final Color selectedColor = hnTheme
            ? Palette.white
            : Theme.of(context).colorScheme.primary;
        final Color unselectedColor = hnTheme ? Palette.black : Palette.grey;
        final double selectedSize = hnTheme ? TextDimens.pt18 : TextDimens.pt14;
        final double unselectedSize = hnTheme
            ? TextDimens.pt12
            : TextDimens.pt10;
        return TabBar(
          controller: tabController,
          dividerHeight: 0,
          isScrollable: true,
          indicatorColor: Theme.of(context).colorScheme.primary,
          indicator: CircleTabIndicator(
            color: Theme.of(context).colorScheme.primary,
            radius: Dimens.pt2,
          ),
          splashFactory: NoSplash.splashFactory,
          indicatorPadding: const EdgeInsets.only(bottom: Dimens.pt8),
          onTap: (_) {
            HapticFeedbackUtils.selection();
          },
          tabAlignment: TabAlignment.center,
          tabs: <Widget>[
            for (int i = 0; i < tabs.length; i++)
              Tab(
                key: ValueKey<StoryType>(tabs[i]),
                child: AnimatedDefaultTextStyle(
                  style: TextStyle(
                    fontFamily: preferences.font.name,
                    fontSize: currentIndex == i ? selectedSize : unselectedSize,
                    color: currentIndex == i ? selectedColor : unselectedColor,
                  ),
                  duration: AppDurations.ms200,
                  child: Text(
                    hnTheme ? tabs[i].label.toLowerCase() : tabs[i].label,
                    key: ValueKey<String>(
                      '${tabs[i].label}-${currentIndex == i}',
                    ),
                  ),
                ),
              ),
            Tab(
              child: CustomDescribedFeatureOverlay(
                onComplete: () => _showOnboarding(context),
                tapTarget: Icon(
                  Icons.person,
                  size: TextDimens.pt16,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                feature: DiscoverableFeature.login,
                child: BlocBuilder<NotificationCubit, NotificationState>(
                  buildWhen:
                      (NotificationState previous, NotificationState current) =>
                          previous.unreadCommentsIds.length !=
                          current.unreadCommentsIds.length,
                  builder: (BuildContext context, NotificationState state) {
                    return Badge(
                      showBadge: state.unreadCommentsIds.isNotEmpty,
                      badgeContent: Container(
                        height: Dimens.pt3,
                        width: Dimens.pt3,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Palette.white,
                        ),
                      ),
                      child: Icon(
                        Icons.person,
                        size: profileSelected
                            ? (hnTheme ? TextDimens.pt20 : TextDimens.pt18)
                            : TextDimens.pt14,
                        color: profileSelected
                            ? selectedColor
                            : unselectedColor,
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

  void _showOnboarding(BuildContext context) {
    Navigator.push<dynamic>(
      context,
      MaterialPageRoute<dynamic>(
        builder: (BuildContext context) => const OnboardingView(),
        fullscreenDialog: true,
      ),
    );
  }
}
