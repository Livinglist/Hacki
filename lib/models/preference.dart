import 'dart:io';

import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_material_color_picker/flutter_material_color_picker.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/palette.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';

extension PreferenceDependenciesExtension on Set<Preference<dynamic>> {
  bool satisfy(Iterable<Preference<dynamic>> preferences) {
    for (final Preference<dynamic> dependency in this) {
      final Preference<dynamic>? concreteDependency = preferences
          .singleWhereOrNull(
            (Preference<dynamic> pref) => pref.key == dependency.key,
          );
      if (concreteDependency?.val != dependency.val) {
        return false;
      }
    }
    return true;
  }
}

abstract final class Preference<T> extends Equatable with SettingsDisplayable {
  const Preference({required this.val});

  final T val;

  String get key;

  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{};

  Preference<T> copyWith({required T? val});

  static final List<Preference<dynamic>> allPreferences =
      UnmodifiableListView<Preference<dynamic>>(<Preference<dynamic>>[
        /// Order of these preferences does not matter.
        FetchModePreference(),
        CommentsOrderPreference(),
        FontPreference(),
        FontSizePreference(),
        const TabOrderPreference(),
        StoryMarkingModePreference(),
        AppColorPreference(),
        DateFormatPreference(),
        HackerNewsDataSourcePreference(),
        const TextScaleFactorPreference(),
        LeadingActionPreference(),
        SecondaryActionPreference(),
        TrailingActionPreference(),
        const SwappedSlidePanesPreference(),
        const ItemMenuActionsPreference(),
        const LanguagePreference(),
        const TranslationLanguagePreference(),
        const ShowTranslationsAutomaticallyPreference(),

        ///
        /// !!! NOTE !!!
        /// The order of items below matters and
        /// reflects the order on in-app settings screen.
        ///
        const RichStoryTilePreference(),
        const RichStoryTileImageDisplayPreference(),
        const PreviewImageAlignmentPreference(),
        const ExpandTileForLongerTextPreference(),
        const IndexedStoryTilePreference(),
        const FaviconModePreference(),
        const MetadataModePreference(),
        const StoryUrlModePreference(),
        const DividerPreference(),

        /// Divider.
        const HideStoryInsteadOfMarkingGray(),
        const MarkReadStoriesModePreference(),

        /// Divider.
        const ManualPaginationPreference(),
        const NotificationModePreference(),
        const SwipeGesturePreference(),
        const DividerPlaceholder(label: 'Thread'),
        const CompactCollapsedTile(),
        const HighlightNewComments(),
        const ShowDeadPreference(),
        const PersistCollapseStateAcrossSessions(),
        const PreserveCollapseStateAfterScreenExit(),
        const ReaderModePreference(),
        const SplitViewPreference(),
        const CollapseModePreference(),
        const CustomTabPreference(),
        const WebViewBottomSheetPreference(),
        const DividerPlaceholder(label: 'Thread Navigation'),
        const SkipButtonsPreference(),
        const HistoryButtonsPreference(),
        const CombineHistoryButtonsPreference(),
        const SkipButtonsIgnoreCollapsedCommentsPreference(),
        const DividerPlaceholder(label: 'Look And Feel'),
        const EyeCandyPreference(),
        const DynamicColorPreference(),
        const HackerNewsThemePreference(),
        const HapticFeedbackPreference(),
        const TrueDarkModePreference(),
        const DevMode(),
      ]);

  @override
  List<Object?> get props => <Object?>[key];
}

final class DividerPlaceholder extends Preference<void> {
  const DividerPlaceholder({required String label})
    : _label = label,
      super(val: null);

  final String _label;

  String get label => switch (_label) {
    'Thread' => 'Thread'.i18n,
    'Thread Navigation' => 'Thread Navigation'.i18n,
    'Look And Feel' => 'Look And Feel'.i18n,
    _ => _label,
  };

  @override
  Preference<void> copyWith({required void val}) {
    throw UnimplementedError();
  }

  @override
  String get key => '';

  @override
  String get title => throw UnimplementedError();

  @override
  List<Object?> get props => <Object?>[_label];
}

abstract final class BooleanPreference extends Preference<bool> {
  const BooleanPreference({required super.val});

  String? dependencyErrorMessage(Iterable<Preference<dynamic>> preferences) {
    final List<String> unmetDependencies = <String>[];

    for (final Preference<dynamic> dependency in dependencies) {
      final Preference<dynamic>? concreteDependency = preferences
          .singleWhereOrNull(
            (Preference<dynamic> pref) => pref.key == dependency.key,
          );
      if (concreteDependency?.val != dependency.val) {
        unmetDependencies.add(
          dependency.val == true
              ? 'enable {preference}'.i18nWith(<String, Object>{
                  'preference': dependency.title,
                })
              : 'disable {preference}'.i18nWith(<String, Object>{
                  'preference': dependency.title,
                }),
        );
      }
    }

    if (unmetDependencies.isEmpty) {
      return null;
    }

    final String dependencyList = unmetDependencies.reduce(
      (String previous, String next) => '{previous} and {next}'.i18nWith(
        <String, Object>{'previous': previous, 'next': next},
      ),
    );
    return 'Please {dependencies} first.'.i18nWith(<String, Object>{
      'dependencies': dependencyList,
    });
  }
}

abstract final class IntPreference extends Preference<int> {
  // A saved index can outlive the list of choices that produced it.
  const IntPreference.index(int? index, int count, {required int fallback})
    : super(
        val: index != null && index >= 0 && index < count ? index : fallback,
      );
}

abstract final class StringPreference extends Preference<String> {
  const StringPreference({required super.val});
}

abstract final class DoublePreference extends Preference<double> {
  const DoublePreference({required super.val});
}

final class DevMode extends BooleanPreference {
  const DevMode({bool? val}) : super(val: val ?? _devModeDefaultValue);

  static const bool _devModeDefaultValue = false;

  @override
  DevMode copyWith({required bool? val}) {
    return DevMode(val: val);
  }

  @override
  String get key => 'devMode';

  @override
  String get title => 'Dev Mode'.i18n;

  @override
  String get subtitle => '';

  @override
  bool get isDisplayable => false;
}

final class SkipButtonsPreference extends BooleanPreference {
  const SkipButtonsPreference({bool? val})
    : super(val: val ?? _skipButtonsPreferenceDefaultValue);

  static const bool _skipButtonsPreferenceDefaultValue = true;

  @override
  SkipButtonsPreference copyWith({required bool? val}) {
    return SkipButtonsPreference(val: val);
  }

  @override
  String get key => 'skipButtonsPreference';

  @override
  String get title => 'Skip Buttons'.i18n;

  @override
  String get subtitle =>
      'show floating buttons on the thread screen to '
              'navigate to the previous or next root comment.'
          .i18n;
}

final class HistoryButtonsPreference extends BooleanPreference {
  const HistoryButtonsPreference({bool? val})
    : super(val: val ?? _historyButtonsPreferenceDefaultValue);

  static const bool _historyButtonsPreferenceDefaultValue = true;

  @override
  HistoryButtonsPreference copyWith({required bool? val}) {
    return HistoryButtonsPreference(val: val);
  }

  @override
  String get key => 'historyButtonsPreference';

  @override
  String get title => 'Back and Forward Buttons'.i18n;

  @override
  String get subtitle =>
      'show floating buttons on the thread screen to go '
              'back or forward between the positions you jumped from.'
          .i18n;
}

final class CombineHistoryButtonsPreference extends BooleanPreference {
  const CombineHistoryButtonsPreference({bool? val})
    : super(val: val ?? _combineHistoryButtonsPreferenceDefaultValue);

  static const bool _combineHistoryButtonsPreferenceDefaultValue = true;

  @override
  CombineHistoryButtonsPreference copyWith({required bool? val}) {
    return CombineHistoryButtonsPreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const SkipButtonsPreference(val: true),
    const HistoryButtonsPreference(val: true),
  };

  @override
  String get key => 'combineHistoryButtonsPreference';

  @override
  String get title => 'Combine Navigation Buttons'.i18n;

  @override
  String get subtitle =>
      'keep the back and forward buttons together with the '
              'skip buttons. If disabled, they can be dragged '
              'around on their own.'
          .i18n;
}

final class SkipButtonsIgnoreCollapsedCommentsPreference
    extends BooleanPreference {
  const SkipButtonsIgnoreCollapsedCommentsPreference({bool? val})
    : super(
        val: val ?? _skipButtonsIgnoreCollapsedCommentsPreferenceDefaultValue,
      );

  static const bool _skipButtonsIgnoreCollapsedCommentsPreferenceDefaultValue =
      true;

  @override
  SkipButtonsIgnoreCollapsedCommentsPreference copyWith({required bool? val}) {
    return SkipButtonsIgnoreCollapsedCommentsPreference(val: val);
  }

  @override
  String get key => 'skipButtonsIgnoreCollapsedCommentsPreference';

  @override
  String get title => 'Skip over Collapsed Comments'.i18n;

  @override
  String get subtitle => 'skip over collapsed comments during navigation.'.i18n;
}

final class SplitViewPreference extends BooleanPreference {
  const SplitViewPreference({bool? val})
    : super(val: val ?? _splitViewPreferenceDefaultValue);

  /// Enable split view by default.
  static const bool _splitViewPreferenceDefaultValue = true;

  @override
  SplitViewPreference copyWith({required bool? val}) {
    return SplitViewPreference(val: val);
  }

  @override
  String get key => 'splitViewPreference';

  @override
  String get title => 'Split View'.i18n;

  @override
  String get subtitle =>
      'enable split view on large screen. Relaunch the app '
              'to see effect.'
          .i18n;

  static bool? _cachedDisplayableResult;

  @override
  bool get isDisplayable {
    if (_cachedDisplayableResult == null) {
      final BuildContext? context = navigatorKey.currentContext;
      if (context != null) {
        final Size size = MediaQuery.of(context).size;
        final DeviceScreenType deviceType = getDeviceType(size);
        if (deviceType == DeviceScreenType.mobile) {
          _cachedDisplayableResult = false;
          return false;
        }
      }
      _cachedDisplayableResult = true;
      return true;
    }

    return _cachedDisplayableResult!;
  }
}

final class EyeCandyPreference extends BooleanPreference {
  const EyeCandyPreference({bool? val})
    : super(val: val ?? _eyeCandyPreferenceDefaultValue);

  static const bool _eyeCandyPreferenceDefaultValue = false;

  @override
  EyeCandyPreference copyWith({required bool? val}) {
    return EyeCandyPreference(val: val);
  }

  @override
  String get key => 'eyeCandyPreference_2.0';

  @override
  String get title => 'Eye Candy'.i18n;

  @override
  String get subtitle => 'get everybody moving.';
}

final class HackerNewsThemePreference extends BooleanPreference {
  const HackerNewsThemePreference({bool? val})
    : super(val: val ?? _hackerNewsThemePreferenceDefaultValue);

  static const bool _hackerNewsThemePreferenceDefaultValue = false;

  @override
  HackerNewsThemePreference copyWith({required bool? val}) {
    return HackerNewsThemePreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const DynamicColorPreference(val: false),
  };

  @override
  String get key => 'hackerNewsThemePreference';

  @override
  String get title => 'Hacker News Theme'.i18n;

  @override
  String get subtitle => 'experimental.'.i18n;
}

final class SwipeGesturePreference extends BooleanPreference {
  const SwipeGesturePreference({bool? val})
    : super(val: val ?? _swipeGestureModeDefaultValue);

  static const bool _swipeGestureModeDefaultValue = false;

  @override
  SwipeGesturePreference copyWith({required bool? val}) {
    return SwipeGesturePreference(val: val);
  }

  @override
  String get key => 'swipeGestureMode';

  @override
  String get title => 'Swipe Gesture for Switching Tabs'.i18n;

  @override
  String get subtitle =>
      'enable swipe gesture for switching between tabs. If '
              'enabled, long press on Story tile to trigger the '
              'action menu and double tap to open the URL (if rich '
              'tile is disabled).'
          .i18n;
}

final class NotificationModePreference extends BooleanPreference {
  const NotificationModePreference({bool? val})
    : super(val: val ?? _notificationModeDefaultValue);

  static const bool _notificationModeDefaultValue = true;

  @override
  NotificationModePreference copyWith({required bool? val}) {
    return NotificationModePreference(val: val);
  }

  @override
  String get key => 'notificationMode';

  @override
  String get title => 'Notification on New Reply'.i18n;

  @override
  String get subtitle =>
      'Hacki scans for new replies to your 15 most recent '
              'comments or stories every 5 minutes while the app '
              'is running in the foreground.'
          .i18n;
}

final class CollapseModePreference extends BooleanPreference {
  const CollapseModePreference({bool? val})
    : super(val: val ?? _collapseModeDefaultValue);

  static const bool _collapseModeDefaultValue = true;

  @override
  CollapseModePreference copyWith({required bool? val}) {
    return CollapseModePreference(val: val);
  }

  @override
  String get key => 'collapseMode';

  @override
  String get title => 'Tap Anywhere to Collapse'.i18n;

  @override
  String get subtitle =>
      'if disabled, tap on the top of comment tile to '
              'collapse.'
          .i18n;
}

final class IndexedStoryTilePreference extends BooleanPreference {
  const IndexedStoryTilePreference({bool? val})
    : super(val: val ?? _indexedStoryTilePreferenceDefaultValue);

  static const bool _indexedStoryTilePreferenceDefaultValue = false;

  @override
  IndexedStoryTilePreference copyWith({required bool? val}) {
    return IndexedStoryTilePreference(val: val);
  }

  @override
  String get key => 'indexedStoryTilePreference';

  @override
  String get title => 'Indexed Story Tile'.i18n;

  @override
  String get subtitle => 'show index on story tile.'.i18n;
}

/// The value deciding whether or not the story
/// tile should display link preview. Defaults to true.
final class RichStoryTilePreference extends BooleanPreference {
  const RichStoryTilePreference({bool? val})
    : super(val: val ?? _richStoryTilePreferenceDefaultValue);

  static const bool _richStoryTilePreferenceDefaultValue = true;

  @override
  RichStoryTilePreference copyWith({required bool? val}) {
    return RichStoryTilePreference(val: val);
  }

  @override
  String get key => 'displayMode';

  @override
  String get title => 'Rich Story Tile'.i18n;

  @override
  String get subtitle => 'show web preview on story tile.'.i18n;
}

final class PreviewImageAlignmentPreference extends BooleanPreference {
  const PreviewImageAlignmentPreference({bool? val})
    : super(val: val ?? _imageAlignmentPreferenceDefaultValue);

  /// true for left, false for right.
  static const bool _imageAlignmentPreferenceDefaultValue = true;

  @override
  PreviewImageAlignmentPreference copyWith({required bool? val}) {
    return PreviewImageAlignmentPreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const RichStoryTilePreference(val: true),
    const RichStoryTileImageDisplayPreference(val: true),
  };

  @override
  String get key => 'previewImageAlignmentPreference';

  @override
  String get title => 'Image Alignment'.i18n;

  @override
  String get subtitle => '';
}

/// When enabled, text on rich story tile will have the same height as
/// the preview image.
final class ExpandTileForLongerTextPreference extends BooleanPreference {
  const ExpandTileForLongerTextPreference({bool? val})
    : super(val: val ?? _expandTileForLongerTextPreferenceDefaultValue);

  static const bool _expandTileForLongerTextPreferenceDefaultValue = false;

  @override
  ExpandTileForLongerTextPreference copyWith({required bool? val}) {
    return ExpandTileForLongerTextPreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const RichStoryTilePreference(val: true),
  };

  @override
  String get key => 'expandTileForLongerTextPreference';

  @override
  String get title => 'Expand Tile for Longer Text'.i18n;

  @override
  String get subtitle => 'more space for more text on rich story tile.'.i18n;
}

final class RichStoryTileImageDisplayPreference extends BooleanPreference {
  const RichStoryTileImageDisplayPreference({bool? val})
    : super(val: val ?? _richStoryTileImageDisplayPreferenceDefaultValue);

  static const bool _richStoryTileImageDisplayPreferenceDefaultValue = true;

  @override
  RichStoryTileImageDisplayPreference copyWith({required bool? val}) {
    return RichStoryTileImageDisplayPreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const RichStoryTilePreference(val: true),
  };

  @override
  String get key => 'largeStoryTileImageDisplayPreference';

  @override
  String get title => 'Show Preview Image'.i18n;

  @override
  String get subtitle => 'show preview image on rich story tile.'.i18n;
}

final class FaviconModePreference extends BooleanPreference {
  const FaviconModePreference({bool? val})
    : super(val: val ?? _faviconModePreferenceDefaultValue);

  static const bool _faviconModePreferenceDefaultValue = true;

  @override
  FaviconModePreference copyWith({required bool? val}) {
    return FaviconModePreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const RichStoryTilePreference(val: false),
  };

  @override
  String get key => 'faviconMode';

  @override
  String get title => 'Show Favicon'.i18n;

  @override
  String get subtitle => 'show favicon on simple story tile.'.i18n;
}

final class MetadataModePreference extends BooleanPreference {
  const MetadataModePreference({bool? val})
    : super(val: val ?? _metadataModeDefaultValue);

  static const bool _metadataModeDefaultValue = true;

  @override
  MetadataModePreference copyWith({required bool? val}) {
    return MetadataModePreference(val: val);
  }

  @override
  String get key => 'metadataMode';

  @override
  String get title => 'Show Metadata'.i18n;

  @override
  String get subtitle =>
      'show number of comments and post date on story tile.'.i18n;
}

final class StoryUrlModePreference extends BooleanPreference {
  const StoryUrlModePreference({bool? val})
    : super(val: val ?? _storyUrlModeDefaultValue);

  static const bool _storyUrlModeDefaultValue = true;

  @override
  StoryUrlModePreference copyWith({required bool? val}) {
    return StoryUrlModePreference(val: val);
  }

  @override
  String get key => 'storyUrlMode';

  @override
  String get title => 'Show URL'.i18n;

  @override
  String get subtitle => 'show URL on story tile.'.i18n;
}

final class DividerPreference extends BooleanPreference {
  const DividerPreference({bool? val})
    : super(val: val ?? _dividerDefaultValue);

  static const bool _dividerDefaultValue = true;

  @override
  DividerPreference copyWith({required bool? val}) {
    return DividerPreference(val: val);
  }

  @override
  String get key => 'dividerPreference';

  @override
  String get title => 'Divider'.i18n;

  @override
  String get subtitle => 'show divider between story tiles.'.i18n;
}

final class ReaderModePreference extends BooleanPreference {
  const ReaderModePreference({bool? val})
    : super(val: val ?? _readerModeDefaultValue);

  static const bool _readerModeDefaultValue = false;

  @override
  ReaderModePreference copyWith({required bool? val}) {
    return ReaderModePreference(val: val);
  }

  @override
  String get key => 'readerMode';

  @override
  String get title => 'Safari Reader'.i18n;

  @override
  String get subtitle =>
      'enter reader mode in Safari directly when it is '
              'available.'
          .i18n;

  @override
  bool get isDisplayable => Platform.isIOS;
}

final class MarkReadStoriesModePreference extends BooleanPreference {
  const MarkReadStoriesModePreference({bool? val})
    : super(val: val ?? _markReadStoriesModeDefaultValue);

  static const bool _markReadStoriesModeDefaultValue = true;

  @override
  MarkReadStoriesModePreference copyWith({required bool? val}) {
    return MarkReadStoriesModePreference(val: val);
  }

  @override
  String get key => 'markReadStoriesMode';

  @override
  String get title => 'Gray Out Read Stories'.i18n;

  @override
  String get subtitle => 'grey out stories you have read.'.i18n;
}

/// Swipe left on home screen story tiles to hide the story instead of
/// marking it gray.
final class HideStoryInsteadOfMarkingGray extends BooleanPreference {
  const HideStoryInsteadOfMarkingGray({bool? val})
    : super(val: val ?? _hideStoryInsteadOfMarkingGray);

  static const bool _hideStoryInsteadOfMarkingGray = false;

  @override
  HideStoryInsteadOfMarkingGray copyWith({required bool? val}) {
    return HideStoryInsteadOfMarkingGray(val: val);
  }

  @override
  String get key => 'hideStoryInsteadOfMarkingGray';

  @override
  String get title => 'Hide Read Stories'.i18n;

  @override
  String get subtitle =>
      'swipe left on story tile or tap on the trash can '
              'icon to hide the story instead of marking it gray.'
          .i18n;
}

final class ManualPaginationPreference extends BooleanPreference {
  const ManualPaginationPreference({bool? val})
    : super(val: val ?? _paginationModeDefaultValue);

  static const bool _paginationModeDefaultValue = false;

  @override
  ManualPaginationPreference copyWith({required bool? val}) {
    return ManualPaginationPreference(val: val);
  }

  @override
  String get key => 'paginationMode';

  @override
  String get title => 'Manual Pagination'.i18n;

  @override
  String get subtitle => 'so you can get stuff done.'.i18n;
}

/// Option to keep collapse state in local persistence.
final class PersistCollapseStateAcrossSessions extends BooleanPreference {
  const PersistCollapseStateAcrossSessions({bool? val})
    : super(val: val ?? _defaultValue);

  static const bool _defaultValue = true;

  @override
  PersistCollapseStateAcrossSessions copyWith({required bool? val}) {
    return PersistCollapseStateAcrossSessions(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const PreserveCollapseStateAfterScreenExit(val: true),
  };

  @override
  String get key => 'persistCollapseStateAcrossSessions';

  @override
  String get title => 'Persist Collapse State'.i18n;

  @override
  String get subtitle =>
      'persist collapse state of comments upon leaving the '
              'app.'
          .i18n;
}

/// Option to keep collapse state in memory.
final class PreserveCollapseStateAfterScreenExit extends BooleanPreference {
  const PreserveCollapseStateAfterScreenExit({bool? val})
    : super(val: val ?? _defaultValue);

  static const bool _defaultValue = true;

  @override
  PreserveCollapseStateAfterScreenExit copyWith({required bool? val}) {
    return PreserveCollapseStateAfterScreenExit(val: val);
  }

  @override
  String get key => 'preserveCollapseStateAfterScreenExit';

  @override
  String get title => 'Preserve Collapse State'.i18n;

  @override
  String get subtitle =>
      'preserve collapse state of comments upon leaving a '
              'thread.'
          .i18n;
}

/// If enabled, collapsed comment tile won't show any comment text preview.
final class CompactCollapsedTile extends BooleanPreference {
  const CompactCollapsedTile({bool? val}) : super(val: val ?? _defaultValue);

  static const bool _defaultValue = false;

  @override
  CompactCollapsedTile copyWith({required bool? val}) {
    return CompactCollapsedTile(val: val);
  }

  @override
  String get key => 'compactCollapsedTile';

  @override
  String get title => 'Hide Preview on Collapse'.i18n;

  @override
  String get subtitle => 'no preview text for collapsed comments.'.i18n;
}

final class HighlightNewComments extends BooleanPreference {
  const HighlightNewComments({bool? val}) : super(val: val ?? _defaultValue);

  static const bool _defaultValue = true;

  @override
  HighlightNewComments copyWith({required bool? val}) {
    return HighlightNewComments(val: val);
  }

  @override
  String get key => 'highlightNewComments';

  @override
  String get title => 'Highlight New Comments'.i18n;

  @override
  String get subtitle => 'highlight new comments since your last visit.'.i18n;
}

/// Whether or not to show dead comments, like showdead on Hacker News.
///
/// Hacker News only publishes the text of dead comments on its website, to
/// logged in users who turned on showdead in their profile there.
final class ShowDeadPreference extends BooleanPreference {
  const ShowDeadPreference({bool? val}) : super(val: val ?? _defaultValue);

  static const bool _defaultValue = false;

  @override
  ShowDeadPreference copyWith({required bool? val}) {
    return ShowDeadPreference(val: val);
  }

  @override
  String get key => 'showDead';

  @override
  String get title => 'Show Dead Comments'.i18n;

  @override
  String get subtitle =>
      'show dead comments when logged in with showdead turned on in '
              'your HN profile.'
          .i18n;
}

/// Whether or not to use Custom Tabs for launching URLs.
/// If false, default browser will be used.
///
/// https://developer.chrome.com/docs/android/custom-tabs/
final class CustomTabPreference extends BooleanPreference {
  const CustomTabPreference({bool? val})
    : super(val: val ?? _customTabModeDefaultValue);

  static const bool _customTabModeDefaultValue = false;

  @override
  CustomTabPreference copyWith({required bool? val}) {
    return CustomTabPreference(val: val);
  }

  @override
  String get key => 'customTabPreference';

  @override
  String get title => 'Use Custom Tabs'.i18n;

  @override
  String get subtitle =>
      'use Custom tabs for URLs. If disabled, default '
              'browser is used instead.'
          .i18n;

  @override
  bool get isDisplayable => Platform.isAndroid;
}

final class WebViewBottomSheetPreference extends BooleanPreference {
  const WebViewBottomSheetPreference({bool? val})
    : super(val: val ?? _defaultValue);

  static const bool _defaultValue = false;

  @override
  WebViewBottomSheetPreference copyWith({required bool? val}) {
    return WebViewBottomSheetPreference(val: val);
  }

  @override
  String get key => 'webViewBottomSheetPreference';

  @override
  String get title => 'Web View Bottom Sheet'.i18n;

  @override
  String get subtitle =>
      "display story's URL in a draggable bottom sheet. "
              '(experimental)'
          .i18n;
}

final class TrueDarkModePreference extends BooleanPreference {
  const TrueDarkModePreference({bool? val})
    : super(val: val ?? _trueDarkModeDefaultValue);

  static const bool _trueDarkModeDefaultValue = false;

  @override
  TrueDarkModePreference copyWith({required bool? val}) {
    return TrueDarkModePreference(val: val);
  }

  @override
  String get key => 'trueDarkMode';

  @override
  String get title => 'True Dark Mode'.i18n;

  @override
  String get subtitle => 'real dark.'.i18n;
}

final class DynamicColorPreference extends BooleanPreference {
  const DynamicColorPreference({bool? val})
    : super(val: val ?? _dynamicColorPreferenceDefaultValue);

  static const bool _dynamicColorPreferenceDefaultValue = false;

  @override
  DynamicColorPreference copyWith({required bool? val}) {
    return DynamicColorPreference(val: val);
  }

  @override
  Set<Preference<dynamic>> get dependencies => <Preference<dynamic>>{
    const HackerNewsThemePreference(val: false),
  };

  @override
  String get key => 'dynamicColor';

  @override
  String get title => 'Dynamic Colors'.i18n;

  @override
  String get subtitle => 'wallpaper colors.'.i18n;

  @override
  bool get isDisplayable => Platform.isAndroid;
}

final class HapticFeedbackPreference extends BooleanPreference {
  const HapticFeedbackPreference({bool? val})
    : super(val: val ?? _hapticFeedbackModeDefaultValue);

  static const bool _hapticFeedbackModeDefaultValue = true;

  @override
  HapticFeedbackPreference copyWith({required bool? val}) {
    return HapticFeedbackPreference(val: val);
  }

  @override
  String get key => 'hapticFeedbackMode';

  @override
  String get title => 'Haptic Feedback'.i18n;

  @override
  String get subtitle => '';
}

final class FetchModePreference extends IntPreference {
  FetchModePreference({int? val})
    : super.index(
        val,
        FetchMode.values.length,
        fallback: FetchMode.eager.index,
      );

  @override
  FetchModePreference copyWith({required int? val}) {
    return FetchModePreference(val: val);
  }

  @override
  String get key => 'fetchMode';

  @override
  String get title => 'Default fetch mode'.i18n;
}

final class CommentsOrderPreference extends IntPreference {
  CommentsOrderPreference({int? val})
    : super.index(
        val,
        CommentsOrder.values.length,
        fallback: CommentsOrder.natural.index,
      );

  @override
  CommentsOrderPreference copyWith({required int? val}) {
    return CommentsOrderPreference(val: val);
  }

  @override
  String get key => 'commentsOrder';

  @override
  String get title => 'Default comments order'.i18n;
}

final class FontPreference extends IntPreference {
  FontPreference({int? val})
    : super.index(val, Font.values.length, fallback: Font.robotoSlab.index);

  @override
  FontPreference copyWith({required int? val}) {
    return FontPreference(val: val);
  }

  @override
  String get key => 'font';

  @override
  String get title => 'Default font'.i18n;
}

final class FontSizePreference extends IntPreference {
  FontSizePreference({int? val})
    : super.index(
        val,
        FontSize.values.length,
        fallback: FontSize.regular.index,
      );

  @override
  FontSizePreference copyWith({required int? val}) {
    return FontSizePreference(val: val);
  }

  @override
  String get key => 'fontSize';

  @override
  String get title => 'Default font size'.i18n;
}

/// The current and available tab orders stored as [StoryType] names.
///
/// Each section uses comma-separated names. A `|` separates the sections
/// so a move takes one write. Older values omit the second section.
/// Names keep selections stable across locale changes and enum insertions.
/// Renaming an enum value requires migrating its saved name.
final class TabOrderPreference extends StringPreference {
  const TabOrderPreference({String? val}) : super(val: val ?? '');

  factory TabOrderPreference.fromTabs(
    Iterable<StoryType> tabs, {
    Iterable<StoryType>? availableTabs,
  }) {
    String names(Iterable<StoryType> section) =>
        section.map((StoryType tab) => tab.name).join(',');

    return TabOrderPreference(
      val: <String>[
        names(tabs),
        if (availableTabs != null) names(availableTabs),
      ].join('|'),
    );
  }

  /// Decodes an older tab order using the indices in [StoryType.defaultTabs].
  ///
  /// A leading zero disappeared when the order was stored as an integer.
  /// For example, `4321` represents `04321`, with Top still in the first slot.
  factory TabOrderPreference.fromLegacy(int order) {
    const List<StoryType> defaults = StoryType.defaultTabs;
    final String digits = order.toString().padLeft(defaults.length, '0');
    final List<StoryType> tabs = <StoryType>[];
    for (final String digit in digits.split('')) {
      final int? index = int.tryParse(digit);
      if (index == null || index >= defaults.length) {
        return const TabOrderPreference();
      }
      tabs.add(defaults[index]);
    }
    return TabOrderPreference.fromTabs(tabs);
  }

  static const String legacyKey = 'tabOrder';
  static final Map<String, StoryType> _tabsByName = StoryType.values
      .asNameMap();

  /// The one to five home tabs in the user's chosen order.
  ///
  /// A shorter list is intentional. Only an empty or malformed preference
  /// needs default tabs to replace missing, duplicate or retired names.
  List<StoryType> get tabs {
    if (val.isEmpty) return StoryType.defaultTabs;
    final List<String> names = val.split('|').first.split(',');
    final Set<StoryType> selected = <StoryType>{
      for (final String name in names) ?_tabsByName[name],
    };
    if (selected.length != names.length) {
      selected.addAll(StoryType.defaultTabs);
    }
    return selected.take(StoryType.defaultTabs.length).toList(growable: false);
  }

  /// The remaining tabs in saved order, followed by any newly added feeds.
  List<StoryType> get availableTabs {
    final List<String> sections = val.split('|');
    final Set<StoryType> available = <StoryType>{
      if (sections.length > 1)
        for (final String name in sections[1].split(',')) ?_tabsByName[name],
      ...StoryType.values,
    }..removeAll(tabs);
    return available.toList(growable: false);
  }

  @override
  TabOrderPreference copyWith({required String? val}) {
    return TabOrderPreference(val: val);
  }

  @override
  String get key => 'tabNames';

  @override
  String get title => 'Tab order'.i18n;
}

final class StoryMarkingModePreference extends IntPreference {
  StoryMarkingModePreference({int? val})
    : super.index(
        val,
        StoryMarkingMode.values.length,
        fallback: StoryMarkingMode.tap.index,
      );

  @override
  StoryMarkingModePreference copyWith({required int? val}) {
    return StoryMarkingModePreference(val: val);
  }

  @override
  String get key => 'storyMarkingMode';

  @override
  String get title => 'Mark as Read on'.i18n;
}

final class AppColorPreference extends IntPreference {
  AppColorPreference({int? val})
    : super.index(
        val,
        materialColors.length,
        fallback: materialColors.indexOf(Palette.deepOrange),
      );

  @override
  AppColorPreference copyWith({required int? val}) {
    return AppColorPreference(val: val);
  }

  @override
  String get key => 'appColor';

  @override
  String get title => 'Accent Color'.i18n;
}

final class TextScaleFactorPreference extends DoublePreference {
  const TextScaleFactorPreference({double? val})
    : super(val: val != null && val >= minScale && val <= maxScale ? val : 1);

  static const double minScale = 0.8;
  static const double maxScale = 1.5;

  @override
  TextScaleFactorPreference copyWith({required double? val}) {
    return TextScaleFactorPreference(val: val);
  }

  @override
  String get key => 'appTextScaleFactor';

  @override
  String get title => 'Default text scale factor'.i18n;
}

final class DateFormatPreference extends IntPreference {
  DateFormatPreference({int? val})
    : super.index(
        val,
        DateDisplayFormat.values.length,
        fallback: DateDisplayFormat.timeAgo.index,
      );

  @override
  DateFormatPreference copyWith({required int? val}) {
    return DateFormatPreference(val: val);
  }

  @override
  String get key => 'dateFormat';

  @override
  String get title => 'Date Format'.i18n;
}

final class HackerNewsDataSourcePreference extends IntPreference {
  HackerNewsDataSourcePreference({int? val})
    : super.index(
        val,
        HackerNewsDataSource.values.length,
        fallback: HackerNewsDataSource.api.index,
      );

  @override
  HackerNewsDataSourcePreference copyWith({required int? val}) {
    return HackerNewsDataSourcePreference(val: val);
  }

  @override
  String get key => 'hackerNewsDataSource';

  @override
  String get title => 'Date Source'.i18n;
}

final class LeadingActionPreference extends IntPreference {
  LeadingActionPreference({int? val})
    : super.index(
        val,
        SlideAction.values.length,
        fallback: SlideAction.upvote.index,
      );

  @override
  LeadingActionPreference copyWith({required int? val}) {
    return LeadingActionPreference(val: val);
  }

  @override
  String get key => 'leadingAction';

  @override
  String get title => 'Leading slide action'.i18n;
}

final class SecondaryActionPreference extends IntPreference {
  SecondaryActionPreference({int? val})
    : super.index(
        val,
        SlideAction.values.length,
        fallback: SlideAction.reply.index,
      );

  @override
  SecondaryActionPreference copyWith({required int? val}) {
    return SecondaryActionPreference(val: val);
  }

  @override
  String get key => 'secondaryAction';

  @override
  String get title => 'Secondary slide action'.i18n;
}

final class TrailingActionPreference extends IntPreference {
  TrailingActionPreference({int? val})
    : super.index(
        val,
        SlideAction.values.length,
        fallback: SlideAction.timeMachine.index,
      );

  @override
  TrailingActionPreference copyWith({required int? val}) {
    return TrailingActionPreference(val: val);
  }

  @override
  String get key => 'trailingAction';

  @override
  String get title => 'Trailing slide action'.i18n;
}

/// Whether the leading/secondary pane and the trailing pane on a comment
/// tile's slidable have been swapped to the opposite side.
/// Not displayed as a standalone switch; toggled via the swap button in
/// the slide action settings.
final class SwappedSlidePanesPreference extends BooleanPreference {
  const SwappedSlidePanesPreference({bool? val})
    : super(val: val ?? _swappedSlidePanesDefaultValue);

  static const bool _swappedSlidePanesDefaultValue = false;

  @override
  SwappedSlidePanesPreference copyWith({required bool? val}) {
    return SwappedSlidePanesPreference(val: val);
  }

  @override
  String get key => 'swappedSlidePanes';

  @override
  String get title => 'Swap slidable panes'.i18n;

  @override
  String get subtitle => '';

  @override
  bool get isDisplayable => false;
}

/// The item bottom sheet has its own editor rather than a settings switch.
final class ItemMenuActionsPreference extends StringPreference {
  const ItemMenuActionsPreference({String? val}) : super(val: val ?? '{}');

  @override
  ItemMenuActionsPreference copyWith({required String? val}) =>
      ItemMenuActionsPreference(val: val);

  @override
  String get key => 'itemMenuActions';

  @override
  String get title => 'Item Menu Actions'.i18n;

  @override
  bool get isDisplayable => false;
}

/// An empty value follows the phone's preferred languages.
final class LanguagePreference extends StringPreference {
  const LanguagePreference({String? val}) : super(val: val ?? '');

  @override
  String get key => 'languagePreference';

  @override
  String get title => 'Language'.i18n;

  @override
  bool get isDisplayable => false;

  @override
  LanguagePreference copyWith({required String? val}) =>
      LanguagePreference(val: val);
}

/// An empty value disables comment translation; other values are BCP 47 tags.
final class TranslationLanguagePreference extends StringPreference {
  const TranslationLanguagePreference({String? val}) : super(val: val ?? '');

  @override
  String get key => 'translationLanguagePreference';

  @override
  String get title => 'Translation Language'.i18n;

  @override
  bool get isDisplayable => false;

  @override
  TranslationLanguagePreference copyWith({required String? val}) =>
      TranslationLanguagePreference(val: val);
}

/// Controls initial comment visibility independently of the translation target.
final class ShowTranslationsAutomaticallyPreference extends BooleanPreference {
  const ShowTranslationsAutomaticallyPreference({bool? val})
    : super(val: val ?? true);

  @override
  String get key => 'showTranslationsAutomaticallyPreference';

  @override
  String get title => 'Show Translations Automatically'.i18n;

  @override
  String get subtitle => 'Show translated comments when opening a thread.'.i18n;

  @override
  bool get isDisplayable => false;

  @override
  ShowTranslationsAutomaticallyPreference copyWith({required bool? val}) =>
      ShowTranslationsAutomaticallyPreference(val: val);
}
