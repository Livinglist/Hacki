import 'dart:async';
import 'dart:io';

import 'package:adaptive_theme/adaptive_theme.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_material_color_picker/flutter_material_color_picker.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/home/home_screen.dart';
import 'package:hacki/screens/settings/widgets/language_settings.dart';
import 'package:hacki/screens/settings/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const String routeName = 'settings';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with ItemActionMixin {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).canvasColor,
        title: Text('Settings'.i18n),
      ),
      body: const SettingsView(),
    );
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView({super.key});

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView>
    with ItemActionMixin, Loggable {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      builder: (BuildContext context, PreferenceState preferenceState) {
        final AuthState authState = context.watch<AuthBloc>().state;
        final bool isLoggedIn = authState.isLoggedIn;
        final User user = authState.user;
        // DropdownMenu caches its selected text. Refresh that state when the
        // resolved locale changes, while retaining each saved selection.
        final Locale locale = Localizations.localeOf(context);
        return SingleChildScrollView(
          child: Column(
            children: <Widget>[
              BlocListener<AuthBloc, AuthState>(
                listenWhen: (AuthState previous, AuthState current) =>
                    previous.isLoggedIn && !current.isLoggedIn,
                listener: (BuildContext context, AuthState state) {
                  if (ModalRoute.of(context)?.isCurrent ?? false) {
                    showSnackBar(
                      content: 'Logged out successfully! {face}'.i18nWith(
                        <String, Object>{'face': Constants.happyFace},
                      ),
                    );
                    HapticFeedbackUtils.success();
                  }
                },
                child: ListTile(
                  leading: Icon(
                    Icons.person,
                    color: isLoggedIn
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(isLoggedIn ? 'Log Out'.i18n : 'Log In'.i18n),
                  subtitle: isLoggedIn
                      ? Text(
                          user.created > 0
                              ? '${user.id}, ${user.description}'
                              : user.id,
                        )
                      : null,
                  onTap: () {
                    if (isLoggedIn) {
                      onLogoutTapped();
                    } else {
                      onLoginTapped();
                    }
                  },
                ),
              ),
              const EnterOfflineModeListTile(),
              const OfflineListTile(),
              const SizedBox(height: Dimens.pt8),
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                overflowSpacing: Dimens.pt12,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: Dimens.pt16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Default fetch mode'.i18n),
                        DropdownMenu<FetchMode>(
                          key: ValueKey<Locale>(locale),
                          initialSelection: preferenceState.fetchMode,
                          dropdownMenuEntries: FetchMode.values
                              .map(
                                (FetchMode val) => DropdownMenuEntry<FetchMode>(
                                  value: val,
                                  label: val.description,
                                ),
                              )
                              .toList(),
                          onSelected: (FetchMode? fetchMode) {
                            if (fetchMode != null) {
                              HapticFeedbackUtils.selection();
                              context.read<PreferenceCubit>().update(
                                FetchModePreference(val: fetchMode.index),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: Dimens.pt16,
                      right: Dimens.pt16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Default comments order'.i18n),
                        DropdownMenu<CommentsOrder>(
                          key: ValueKey<Locale>(locale),
                          initialSelection: preferenceState.order,
                          dropdownMenuEntries: CommentsOrder.values
                              .map(
                                (CommentsOrder val) =>
                                    DropdownMenuEntry<CommentsOrder>(
                                      value: val,
                                      label: val.description,
                                    ),
                              )
                              .toList(),
                          onSelected: (CommentsOrder? order) {
                            if (order != null) {
                              HapticFeedbackUtils.selection();
                              context.read<PreferenceCubit>().update(
                                CommentsOrderPreference(val: order.index),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Dimens.pt12),
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                overflowSpacing: Dimens.pt12,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: Dimens.pt16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Date time display of comments'.i18n),
                        DropdownMenu<DateDisplayFormat>(
                          key: ValueKey<Locale>(locale),
                          initialSelection: preferenceState.displayDateFormat,
                          dropdownMenuEntries: DateDisplayFormat.values
                              .map(
                                (DateDisplayFormat val) =>
                                    DropdownMenuEntry<DateDisplayFormat>(
                                      value: val,
                                      label: val.description,
                                    ),
                              )
                              .toList(),
                          onSelected: (DateDisplayFormat? order) {
                            if (order != null) {
                              HapticFeedbackUtils.selection();
                              context.read<PreferenceCubit>().update(
                                DateFormatPreference(val: order.index),
                              );
                              DateDisplayFormat.clearCache();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: Dimens.pt16,
                      right: Dimens.pt16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Data source'.i18n),
                        BlocSelector<StoriesBloc, StoriesState, bool>(
                          selector: (StoriesState state) =>
                              state.statusByType.values.any(
                                (Status status) => status == Status.inProgress,
                              ),
                          builder: (BuildContext context, bool isInProgress) {
                            return DropdownMenu<HackerNewsDataSource>(
                              key: ValueKey<Locale>(locale),
                              initialSelection: preferenceState.dataSource,
                              dropdownMenuEntries: HackerNewsDataSource.values
                                  .map(
                                    (HackerNewsDataSource val) =>
                                        DropdownMenuEntry<HackerNewsDataSource>(
                                          value: val,
                                          label: val.description,
                                        ),
                                  )
                                  .toList(),
                              onSelected: (HackerNewsDataSource? source) {
                                if (source != null) {
                                  HapticFeedbackUtils.selection();
                                  context.read<PreferenceCubit>().update(
                                    HackerNewsDataSourcePreference(
                                      val: source.index,
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Dimens.pt12),
              const TabBarSettings(),
              const SizedBox(height: Dimens.pt8),
              const TextScaleFactorSettings(),
              const Divider(),
              AnimatedSize(
                duration: AppDurations.ms300,
                child: StoryTile(
                  shouldShowWebPreview: preferenceState.isRichStoryTileEnabled,
                  shouldShowMetadata: preferenceState.isMetadataEnabled,
                  shouldShowUrl: preferenceState.isUrlEnabled,
                  shouldShowFavicon: preferenceState.isFaviconEnabled,
                  shouldShowPreviewImage:
                      preferenceState.isStoryTilePreviewImageEnabled,
                  isExpandedTileEnabled: preferenceState.isExpandedTileEnabled,
                  isIndexedStoryTileEnabled:
                      preferenceState.isIndexedStoryTileEnabled,
                  isImageLeftAligned: preferenceState.isPreviewImageLeftAligned,
                  index: 0,
                  story: Story.placeholder(),
                  onTap: () =>
                      LinkUtils.launch(Constants.guidelineLink, context),
                ),
              ),
              const Divider(),
              for (final Preference<dynamic> preference
                  in preferenceState.settingsPreferences) ...<Widget>[
                if (preference is DividerPlaceholder)
                  SizedBox(
                    height: Dimens.pt36,
                    child: Flex(
                      mainAxisAlignment: MainAxisAlignment.center,
                      direction: Axis.horizontal,
                      children: <Widget>[
                        SizedBoxes.pt12,
                        const Flexible(child: Divider()),
                        SizedBoxes.pt12,
                        Text(preference.label),
                        SizedBoxes.pt12,
                        const Flexible(child: Divider()),
                        SizedBoxes.pt12,
                      ],
                    ),
                  )
                else if (preference is PreviewImageAlignmentPreference)
                  FadeIn(
                    child: ListTile(
                      enabled: preference.dependencies.satisfy(
                        preferenceState.preferences,
                      ),
                      title: Text(preference.title),
                      trailing: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: <ButtonSegment<bool>>[
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('Left'.i18n),
                          ),
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Right'.i18n),
                          ),
                        ],
                        selected: <bool>{
                          preferenceState.isOn(preference as BooleanPreference),
                        },
                        onSelectionChanged:
                            preference.dependencies.satisfy(
                              preferenceState.preferences,
                            )
                            ? (Set<bool> val) {
                                HapticFeedbackUtils.light();
                                if (!preference.dependencies.satisfy(
                                  preferenceState.preferences,
                                )) {
                                  showDependencyError(preference);
                                  return;
                                }
                                context.read<PreferenceCubit>().update(
                                  preference.copyWith(val: val.single),
                                );
                              }
                            : null,
                      ),
                    ),
                  )
                else if (preference is! SplitViewPreference ||
                    context.supportsSplitView)
                  InkWell(
                    onTap:
                        preference.dependencies.satisfy(
                          preferenceState.preferences,
                        )
                        ? null
                        : () {
                            showDependencyError(preference);
                          },
                    child: SwitchListTile(
                      key: ValueKey<String>(preference.key),
                      title: Text(preference.title),
                      subtitle: preference.subtitle.isNotEmpty
                          ? Text(preference.subtitle)
                          : null,
                      value: preferenceState.isOn(
                        preference as BooleanPreference,
                      ),
                      onChanged:
                          preference.dependencies.satisfy(
                            preferenceState.preferences,
                          )
                          ? (bool val) {
                              HapticFeedbackUtils.light();

                              if (val &&
                                  !preference.dependencies.satisfy(
                                    preferenceState.preferences,
                                  )) {
                                showDependencyError(preference);
                                return;
                              }

                              context.read<PreferenceCubit>().update(
                                preference.copyWith(val: val),
                              );

                              if (preference is MarkReadStoriesModePreference &&
                                  val == false) {
                                context.read<StoriesBloc>().add(
                                  ClearAllReadStories(),
                                );
                              }
                            }
                          : null,
                      activeThumbColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                if (preference is DividerPlaceholder &&
                    preference ==
                        Preference.allPreferences
                            .whereType<DividerPlaceholder>()
                            .first)
                  const SlideActionSettings(),
                if (preference is MarkReadStoriesModePreference) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Dimens.pt16,
                    ),
                    child: DropdownMenu<StoryMarkingMode>(
                      key: ValueKey<Locale>(locale),
                      enabled: preferenceState.isMarkReadStoriesEnabled,
                      label: Text(StoryMarkingModePreference().title),
                      initialSelection: preferenceState.storyMarkingMode,
                      onSelected: (StoryMarkingMode? storyMarkingMode) {
                        if (storyMarkingMode != null) {
                          HapticFeedbackUtils.selection();
                          context.read<PreferenceCubit>().update(
                            StoryMarkingModePreference(
                              val: storyMarkingMode.index,
                            ),
                          );
                        }
                      },
                      dropdownMenuEntries: StoryMarkingMode.values
                          .map(
                            (StoryMarkingMode val) =>
                                DropdownMenuEntry<StoryMarkingMode>(
                                  value: val,
                                  label: val.label,
                                ),
                          )
                          .toList(),
                      inputDecorationTheme: const InputDecorationTheme(
                        disabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: Palette.grey),
                        ),
                      ),
                      expandedInsets: EdgeInsets.zero,
                    ),
                  ),
                  SizedBoxes.pt12,
                  const Divider(),
                ],
                if (preference is DividerPreference) const Divider(),
              ],
              ListTile(
                title: Text('Accent Color'.i18n),
                onTap: showColorPicker,
              ),
              ListTile(title: Text('Font'.i18n), onTap: showFontSettingDialog),
              ListTile(
                title: Text('Theme'.i18n),
                onTap: showThemeSettingDialog,
              ),
              const LanguageSettings(),
              if (NativeTranslationService.isIncluded)
                const TranslationSettings(),
              const Divider(),
              ListTile(
                title: Text('Filter Domains'.i18n),
                onTap: onFilterDomainsTapped,
              ),
              ListTile(
                title: Text('Filter Keywords'.i18n),
                onTap: onFilterKeywordsTapped,
              ),
              ListTile(
                title: Text('Export Favorites'.i18n),
                onTap: onExportFavoritesTapped,
              ),
              ListTile(
                title: Text('Import Favorites'.i18n),
                onTap: () => onImportFavoritesTapped(context.read<FavCubit>()),
              ),
              ListTile(
                title: Text('Clear Favorites'.i18n),
                onTap: showClearFavoritesDialog,
              ),
              ListTile(
                title: Text('Clear Cache'.i18n),
                onTap: showClearCacheDialog,
              ),
              ListTile(
                title: Text('Restore Default Settings'.i18n),
                onTap: showRestoreDefaultSettingsDialog,
              ),
              const ProxyListTile(),
              if (preferenceState.isDevModeEnabled) ...<Widget>[
                ListTile(
                  title: Text('Logs'.i18n),
                  onTap: () {
                    context.go(Paths.logs.landing);
                  },
                ),
                ListTile(
                  title: Text('Reset Changelog Dialog'.i18n),
                  onTap: () async {
                    HapticFeedbackUtils.light();
                    await locator
                        .get<PreferenceRepository>()
                        .resetChangelogDialog();
                  },
                ),
                ListTile(
                  title: Text('Reset Feature Discovery'.i18n),
                  onTap: () {
                    HapticFeedbackUtils.light();
                    locator.get<PreferenceRepository>().resetTourStatus();
                    FeatureDiscovery.clearPreferences(
                      context,
                      DiscoverableFeature.values.map(
                        (DiscoverableFeature f) => f.featureId,
                      ),
                    );
                  },
                ),
                ListTile(
                  title: Text('Reset Feedback Request'.i18n),
                  onTap: () {
                    HapticFeedbackUtils.light();
                    context.read<ReviewRequestCubit>().reset();
                  },
                ),
                ListTile(
                  title: Text('Reset Tips'.i18n),
                  onTap: () {
                    HapticFeedbackUtils.light();
                    context.read<TipsCubit>().reset();
                  },
                ),
              ],
              const Divider(),
              ListTile(
                title: Text('Feature Request'.i18n),
                onTap: () => LinkUtils.launch(Constants.githubLink, context),
              ),
              ListTile(
                title: Text('Rate Hacki : )'.i18n),
                onTap: () {
                  LinkUtils.launch(
                    Platform.isIOS
                        ? Constants.appStoreLink
                        : Constants.googlePlayLink,
                    context,
                  );
                },
              ),
              ListTile(
                title: Text('Changelog'.i18n),
                onTap: () => context.push(Paths.changelog.landing),
              ),
              AboutHackiListTile(
                subtitle: Constants.magicWord,
                onTap: showAboutHackiDialog,
                onToggleDevMode: () {
                  context.go(HomeScreen.routeName);
                  final DevMode updatedDevMode = DevMode(
                    val: !preferenceState.isDevModeEnabled,
                  );
                  context.read<PreferenceCubit>().update(updatedDevMode);
                  HapticFeedbackUtils.heavy();
                  if (updatedDevMode.val) {
                    showSnackBar(content: 'You are a dev now.'.i18n);
                  } else {
                    showSnackBar(content: 'Dev mode disabled.'.i18n);
                  }
                },
              ),
              const SizedBox(height: Dimens.pt200),
            ],
          ),
        );
      },
    );
  }

  void onLogoutTapped() {
    final AuthBloc authBloc = context.read<AuthBloc>();

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          content: Text(
            'Log out as {username}?'.i18nWith(<String, Object>{
              'username': authBloc.state.username,
            }),
            style: const TextStyle(fontSize: TextDimens.pt16),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () {
                context.pop();
                context.read<AuthBloc>().add(AuthLogout());
                context.read<SubmittedCubit>().reset();
              },
              child: Text('Log out'.i18n),
            ),
          ],
        );
      },
    );
  }

  void showDependencyError(Preference<dynamic> preference) {
    if (preference is! BooleanPreference) {
      return;
    }
    final String? message = preference.dependencyErrorMessage(
      context.read<PreferenceCubit>().state.preferences,
    );
    if (message != null) {
      context
        ..removeSnackBar()
        ..showErrorSnackBar(message);
    }
  }

  void showHackerNewsThemeError() {
    showDependencyError(const DynamicColorPreference(val: true));
  }

  void showDynamicColorError() {
    showDependencyError(const HackerNewsThemePreference(val: true));
  }

  void showFontSettingDialog() {
    if (context.read<PreferenceCubit>().state.isHackerNewsThemeEnabled) {
      showHackerNewsThemeError();
      return;
    }
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return BlocBuilder<PreferenceCubit, PreferenceState>(
          buildWhen: (PreferenceState previous, PreferenceState current) =>
              previous.font != current.font,
          builder: (BuildContext context, PreferenceState state) {
            return AlertDialog(
              content: RadioGroup<Font>(
                groupValue: state.font,
                onChanged: (Font? val) {
                  if (val != null) {
                    context.read<PreferenceCubit>().update(
                      FontPreference(val: val.index),
                    );
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final Font font in Font.values)
                      RadioListTile<Font>(
                        value: font,
                        title: Text(
                          font.uiLabel,
                          style: TextStyle(fontFamily: font.name),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void showThemeSettingDialog() {
    if (context.read<PreferenceCubit>().state.isHackerNewsThemeEnabled) {
      showHackerNewsThemeError();
      return;
    }
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        final AdaptiveThemeMode themeMode = AdaptiveTheme.of(context).mode;
        return AlertDialog(
          content: RadioGroup<AdaptiveThemeMode>(
            groupValue: themeMode,
            onChanged: updateThemeSetting,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                RadioListTile<AdaptiveThemeMode>(
                  value: AdaptiveThemeMode.light,
                  title: Text('Light'.i18n),
                ),
                RadioListTile<AdaptiveThemeMode>(
                  value: AdaptiveThemeMode.dark,
                  title: Text('Dark'.i18n),
                ),
                RadioListTile<AdaptiveThemeMode>(
                  value: AdaptiveThemeMode.system,
                  title: Text('System'.i18n),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void updateThemeSetting(AdaptiveThemeMode? val) {
    switch (val) {
      case AdaptiveThemeMode.light:
        AdaptiveTheme.of(context).setLight();
      case AdaptiveThemeMode.dark:
        AdaptiveTheme.of(context).setDark();
      case AdaptiveThemeMode.system:
      case null:
        AdaptiveTheme.of(context).setSystem();
    }

    final Brightness brightness =
        SchedulerBinding.instance.platformDispatcher.platformBrightness;
    ThemeUtils.updateStatusBarSetting(brightness, val);
  }

  void showColorPicker() {
    final PreferenceState preferenceState = context
        .read<PreferenceCubit>()
        .state;
    if (preferenceState.isHackerNewsThemeEnabled) {
      showHackerNewsThemeError();
      return;
    }
    if (preferenceState.isDynamicColorEnabled) {
      showDynamicColorError();
      return;
    }
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          contentPadding: const EdgeInsets.all(Dimens.pt18),
          title: Text(AppColorPreference().title),
          content: MaterialColorPicker(
            colors: materialColors,
            selectedColor: context.read<PreferenceCubit>().state.appColor,
            onMainColorChange: (ColorSwatch<dynamic>? color) {
              ColorUtils.levelToRainbowBorderColors.clear();
              context.read<PreferenceCubit>().update(
                AppColorPreference(
                  val: materialColors.indexOf(color ?? Palette.deepOrange),
                ),
              );
              context.pop();
            },
            onBack: context.pop,
          ),
        );
      },
    );
  }

  void showRestoreDefaultSettingsDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Restore default settings?'.i18n),
          content: Text('Your existing settings will be wiped out.'.i18n),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () {
                context.pop();

                context.read<PreferenceCubit>().restoreDefaultSettings();

                HapticFeedbackUtils.success();
                showSnackBar(content: 'Default settings restored.'.i18n);
              },
              child: Text(
                'Yes'.i18n,
                style: const TextStyle(color: Palette.red),
              ),
            ),
          ],
        );
      },
    );
  }

  void showClearCacheDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Clear cache?'.i18n),
          content: Text('Clear all cached images, stories and comments.'.i18n),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () {
                context.pop();
                locator.get<OfflineRepository>().deleteAll();
                locator.get<HistoryRepository>().clearAllReadStoryIds();
                DefaultCacheManager().emptyCache();
                locator.get<SembastRepository>()
                  ..deleteAllCachedItems()
                  ..deleteCachedComments()
                  ..deleteCachedMetadata();
                locator.get<CollapseStateCacheRepository>().clear();
                unawaited(NativeTranslationService.instance.clearCache());

                HapticFeedbackUtils.success();
                showSnackBar(content: 'Cache cleared!'.i18n);
              },
              child: Text(
                'Yes'.i18n,
                style: const TextStyle(color: Palette.red),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> showAboutHackiDialog() async {
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();
    final String version = packageInfo.version;

    if (mounted) {
      showAboutDialog(
        context: context,
        applicationName: 'Hacki',
        applicationVersion: 'v$version',
        applicationIcon: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(Dimens.pt12)),
          child: Image.asset(
            Constants.hackiIconPath,
            height: Dimens.pt50,
            width: Dimens.pt50,
          ),
        ),
        children: <Widget>[
          ElevatedButton(
            onPressed: () => LinkUtils.launch(Constants.portfolioLink, context),
            child: Row(
              children: <Widget>[
                const FaIcon(FontAwesomeIcons.addressCard),
                const SizedBox(width: Dimens.pt12),
                Text('Developer'.i18n),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => LinkUtils.launch(Constants.githubLink, context),
            child: Row(
              children: <Widget>[
                const FaIcon(FontAwesomeIcons.github),
                const SizedBox(width: Dimens.pt12),
                Text('Source code'.i18n),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => LinkUtils.launch(
              Platform.isIOS
                  ? Constants.appStoreLink
                  : Constants.googlePlayLink,
              context,
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.thumb_up),
                const SizedBox(width: Dimens.pt12),
                Text('Like this app?'.i18n),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => LinkUtils.launch(Constants.spotifyLink, context),
            child: Row(
              children: <Widget>[
                const Icon(FeatherIcons.music),
                const SizedBox(width: Dimens.pt12),
                Text('Music I listen to'.i18n),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () =>
                LinkUtils.launch(Constants.privacyPolicyLink, context),
            child: Row(
              children: <Widget>[
                const Icon(Icons.privacy_tip_outlined),
                const SizedBox(width: Dimens.pt12),
                Text('Privacy policy'.i18n),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onReportIssueTapped,
            child: Row(
              children: <Widget>[
                const Icon(Icons.bug_report_outlined),
                const SizedBox(width: Dimens.pt12),
                Text('Report issue'.i18n),
              ],
            ),
          ),
        ],
      );
    }
  }

  Future<void> onReportIssueTapped() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          actionsPadding: const EdgeInsets.all(Dimens.pt16),
          actions: <Widget>[
            ElevatedButton(
              onPressed: onSendEmailTapped,
              child: Row(
                children: <Widget>[
                  const Icon(Icons.email),
                  const SizedBox(width: Dimens.pt12),
                  Text('Email'.i18n),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: () => onGithubTapped(context.rect),
              child: const Row(
                children: <Widget>[
                  Icon(Icons.bug_report_outlined),
                  SizedBox(width: Dimens.pt12),
                  Text('GitHub'),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// Send an email with log attached.
  Future<void> onSendEmailTapped() async {
    final String body =
        'Please describe how to reproduce the bug or what '
                'you did before the bug occurred:'
            .i18n;
    final String subject = 'Found a bug in Hacki'.i18n;
    final Directory tempDir = await getTemporaryDirectory();
    final String previousLogPath =
        '${tempDir.path}/${Constants.previousLogFileName}';

    await LogUtils.exportLogs();

    final Email email = Email(
      body: body,
      subject: subject,
      recipients: <String>[Constants.supportEmail],
      attachmentPaths: <String>[previousLogPath],
    );

    await FlutterEmailSender.send(email);
  }

  /// Open an issue on GitHub.
  Future<void> onGithubTapped(Rect? rect) async {
    try {
      final File originalFile = await LogUtils.exportLogs();
      final XFile file = XFile(originalFile.path);
      final ShareResult result = await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[file],
          subject: 'hacki_log',
          sharePositionOrigin: rect,
        ),
      );

      if (result.status == ShareResultStatus.success) {
        LinkUtils.launchInExternalBrowser(Constants.githubIssueLink);
      }
    } catch (error, stackTrace) {
      logError(error, stackTrace: stackTrace);
    }
  }

  void onFilterDomainsTapped() {
    final FilterCubit filterCubit = context.read<FilterCubit>();
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => BlocProvider<FilterCubit>.value(
        value: filterCubit,
        child: const FilterDomainsDialog(),
      ),
    );
  }

  void onFilterKeywordsTapped() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Filter Keywords'.i18n,
            style: const TextStyle(fontSize: TextDimens.pt16),
          ),
          content: BlocBuilder<FilterCubit, FilterState>(
            builder: (BuildContext context, FilterState state) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (state.keywords.isEmpty)
                    CenteredText(
                      text:
                          'Stories or comments containing '
                                  'these keywords will be hidden.'
                              .i18n,
                    ),
                  Wrap(
                    spacing: Dimens.pt4,
                    children: <Widget>[
                      for (final String keyword in state.keywords)
                        ActionChip(
                          avatar: const Icon(
                            Icons.close,
                            size: TextDimens.pt14,
                          ),
                          label: Text(keyword),
                          onPressed: () => context
                              .read<FilterCubit>()
                              .removeKeyword(keyword),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: onAddKeywordTapped,
              child: Text('Add keyword'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Okay'.i18n),
            ),
          ],
        );
      },
    );
  }

  void onAddKeywordTapped() {
    final TextEditingController controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: TextField(autofocus: true, controller: controller),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () {
                final String keyword = controller.text.trim();
                if (keyword.isEmpty) return;
                context.read<FilterCubit>().addKeyword(keyword.toLowerCase());
                context.pop();
              },
              child: Text('Confirm'.i18n),
            ),
          ],
        );
      },
    );
  }

  Future<void> onExportFavoritesTapped() async {
    return showModalBottomSheet<ExportDestination>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ...ExportDestination.values.map(
                (ExportDestination e) => ListTile(
                  leading: Icon(e.icon),
                  title: Text(e.label),
                  onTap: () => context.pop<ExportDestination>(e),
                ),
              ),
            ],
          ),
        );
      },
    ).then(
      (ExportDestination? destination) => exportFavorites(to: destination),
    );
  }

  Future<void> onImportFavoritesTapped(FavCubit favCubit) async {
    // Let the user pick the source QR camera or a plain text file
    final ImportSource? importSource = await showModalBottomSheet<ImportSource>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.qr_code_scanner),
                title: Text('QR Code'.i18n),
                onTap: () => context.pop(ImportSource.qrCode),
              ),
              ListTile(
                leading: const Icon(Icons.file_open_outlined),
                title: Text('From File'.i18n),
                onTap: () => context.pop(ImportSource.file),
              ),
            ],
          ),
        );
      },
    );

    if (importSource == null) return; // user dismissed

    String? data;

    switch (importSource) {
      case ImportSource.qrCode:
        data = await router.push(Paths.qrCode.scanner) as String?;
      case ImportSource.file:
        final PlatformFile? result = await FilePicker.pickFile();
        if (result == null) return;
        final List<int> bytes = await result.readAsBytes();
        if (!mounted) return;
        if (bytes.isEmpty) {
          showSnackBar(content: 'Could not read file.'.i18n);
          return;
        }
        data = String.fromCharCodes(bytes).trim();
    }

    // Identical parsing to QR path, one integer ID per line
    final List<int>? ids = data
        ?.split('\n')
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    if (ids == null || ids.isEmpty) return;
    for (final int id in ids) {
      await favCubit.addFav(id);
    }
    if (!mounted) return;
    showSnackBar(content: 'Favorites imported successfully.'.i18n);
  }

  Future<void> exportFavorites({required ExportDestination? to}) async {
    final ExportDestination? destination = to;
    if (destination == null) return;

    final List<int> allFavorites = context.read<FavCubit>().state.favIds;
    if (allFavorites.isEmpty) {
      showSnackBar(content: "You don't have any favorite item.".i18n);
      return;
    }
    final String allFavoritesStr = allFavorites.take(100).join('\n');

    switch (destination) {
      case ExportDestination.qrCode:
        await router.push(Paths.qrCode.viewer, extra: allFavoritesStr);
      case ExportDestination.clipBoard:
        try {
          await Clipboard.setData(
            ClipboardData(text: allFavoritesStr),
          ).whenComplete(HapticFeedbackUtils.selection);
          if (!mounted) return;
          showSnackBar(
            content: 'Ids of favorites have been copied to clipboard.'.i18n,
          );
        } catch (error, stackTrace) {
          logError(error, stackTrace: stackTrace);
        }
    }
  }

  void showClearFavoritesDialog() {
    showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Remove all favorites?'.i18n),
          content: Text(
            'This will not affect favorites saved in your '
                    'Hacker News account.'
                .i18n,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () {
                context.pop();
                try {
                  context.read<FavCubit>().removeAll();
                  showSnackBar(
                    content: 'All favorites have been removed.'.i18n,
                  );
                } catch (error, stackTrace) {
                  logError(error, stackTrace: stackTrace);
                }
              },
              child: Text(
                'Confirm'.i18n,
                style: const TextStyle(color: Palette.red),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  String get logIdentifier => 'Settings';
}
