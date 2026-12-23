part of 'preference_cubit.dart';

class PreferenceState extends Equatable {
  const PreferenceState({required this.preferences, required this.status});

  PreferenceState.init()
    : preferences = <Preference<dynamic>>{...Preference.allPreferences},
      status = Status.idle;

  final Set<Preference<dynamic>> preferences;
  final Status status;

  Iterable<Preference<dynamic>> get settingsPreferences => preferences.where(
    (Preference<dynamic> p) =>
        p.isDisplayable && (p is BooleanPreference || p is DividerPlaceholder),
  );

  PreferenceState copyWith({
    Set<Preference<dynamic>>? preferences,
    Status? status,
  }) {
    return PreferenceState(
      preferences: preferences ?? this.preferences,
      status: status ?? this.status,
    );
  }

  PreferenceState copyWithPreference<T extends Preference<dynamic>>(
    T preference,
  ) {
    return PreferenceState(
      preferences: <Preference<dynamic>>{
        ...preferences.toList()
          ..remove(preference)
          ..insert(Preference.allPreferences.indexOf(preference), preference),
      },
      status: status,
    );
  }

  bool isOn<T extends BooleanPreference>(T preference) {
    return preferences
            .whereType<BooleanPreference>()
            .singleWhere(
              (BooleanPreference e) => e.runtimeType == preference.runtimeType,
            )
            .val &&
        preference.dependencies.satisfy(preferences);
  }

  bool _isOn<T extends BooleanPreference>() {
    return preferences
        .whereType<BooleanPreference>()
        .singleWhere((BooleanPreference e) => e.runtimeType == T)
        .val;
  }

  bool get areSkipButtonsEnabled => _isOn<SkipButtonsPreference>();

  bool get areHistoryButtonsEnabled => _isOn<HistoryButtonsPreference>();

  bool get areHistoryButtonsCombined =>
      areSkipButtonsEnabled &&
      areHistoryButtonsEnabled &&
      _isOn<CombineHistoryButtonsPreference>();

  bool get areHistoryButtonsSeparate =>
      areHistoryButtonsEnabled &&
      (!areSkipButtonsEnabled || !_isOn<CombineHistoryButtonsPreference>());

  bool get areCollapsedCommentsIgnored =>
      _isOn<SkipButtonsIgnoreCollapsedCommentsPreference>();

  bool get isNotificationEnabled => _isOn<NotificationModePreference>();

  bool get isRichStoryTileEnabled => _isOn<RichStoryTilePreference>();

  bool get isIndexedStoryTileEnabled => _isOn<IndexedStoryTilePreference>();

  bool get isExpandedTileEnabled => _isOn<ExpandTileForLongerTextPreference>();

  bool get isStoryTilePreviewImageEnabled =>
      _isOn<RichStoryTileImageDisplayPreference>();

  bool get isDividerEnabled => _isOn<DividerPreference>();

  bool get isFaviconEnabled => _isOn<FaviconModePreference>();

  bool get isReaderEnabled => _isOn<ReaderModePreference>();

  bool get isHideInsteadOfMarkingGrayEnabled =>
      _isOn<HideStoryInsteadOfMarkingGray>();

  bool get isMarkReadStoriesEnabled => _isOn<MarkReadStoriesModePreference>();

  bool get isMetadataEnabled => _isOn<MetadataModePreference>();

  bool get isUrlEnabled => _isOn<StoryUrlModePreference>();

  bool get isTapAnywhereToCollapseEnabled => _isOn<CollapseModePreference>();

  bool get isSwipeGestureEnabled => _isOn<SwipeGesturePreference>();

  bool get isSplitViewEnabled => _isOn<SplitViewPreference>();

  bool get isCustomTabEnabled => _isOn<CustomTabPreference>();

  bool get isWebViewBottomSheetEnabled => _isOn<WebViewBottomSheetPreference>();

  bool get isManualPaginationEnabled => _isOn<ManualPaginationPreference>();

  bool get isTrueDarkModeEnabled => _isOn<TrueDarkModePreference>();

  bool get isHapticFeedbackEnabled => _isOn<HapticFeedbackPreference>();

  bool get isEyeCandyEnabled => _isOn<EyeCandyPreference>();

  bool get isDevModeEnabled => _isOn<DevMode>();

  bool get areSlidePanesSwapped => _isOn<SwappedSlidePanesPreference>();

  bool get isDynamicColorEnabled => _isOn<DynamicColorPreference>();

  bool get isHackerNewsThemeEnabled => _isOn<HackerNewsThemePreference>();

  bool get isPreviewImageLeftAligned =>
      _isOn<PreviewImageAlignmentPreference>();

  bool get isCompactCollapsedTileEnabled => _isOn<CompactCollapsedTile>();

  bool get shouldHighlightNewComments => _isOn<HighlightNewComments>();

  bool get isThreadActivityEnabled => _isOn<ThreadActivityPreference>();

  bool get isShowDeadEnabled => _isOn<ShowDeadPreference>();

  bool get shouldPreserveCollapseStateAfterScreenExit =>
      _isOn<PreserveCollapseStateAfterScreenExit>();

  bool get shouldPersistCollapseStateAcrossSessions =>
      shouldPreserveCollapseStateAfterScreenExit &&
      _isOn<PersistCollapseStateAcrossSessions>();

  String get languageCode =>
      preferences.singleWhereType<LanguagePreference>().val;

  String get translationLanguageCode =>
      preferences.singleWhereType<TranslationLanguagePreference>().val;

  bool get shouldShowTranslationsAutomatically =>
      _isOn<ShowTranslationsAutomaticallyPreference>();

  double get textScaleFactor =>
      preferences.singleWhereType<TextScaleFactorPreference>().val;

  MaterialColor get appColor {
    return materialColors.elementAt(
          preferences.singleWhereType<AppColorPreference>().val,
        )
        as MaterialColor;
  }

  HackerNewsDataSource get dataSource {
    return HackerNewsDataSource.values.elementAt(
      preferences.singleWhereType<HackerNewsDataSourcePreference>().val,
    );
  }

  List<StoryType> get tabs {
    final String result = preferences
        .singleWhereType<TabOrderPreference>()
        .val
        .toString();
    final List<int> tabIndexes = List<int>.generate(
      result.length,
      (int index) => result.codeUnitAt(index) - 48,
    );
    final List<StoryType> tabs = tabIndexes
        .map((int index) => StoryType.values.elementAt(index))
        .toList();

    if (tabs.length < StoryType.values.length) {
      tabs.insert(0, StoryType.values.first);
    }
    return tabs;
  }

  StoryMarkingMode get storyMarkingMode => StoryMarkingMode.values.elementAt(
    preferences.singleWhereType<StoryMarkingModePreference>().val,
  );

  FetchMode get fetchMode => FetchMode.values.elementAt(
    preferences.singleWhereType<FetchModePreference>().val,
  );

  CommentsOrder get order => CommentsOrder.values.elementAt(
    preferences.singleWhereType<CommentsOrderPreference>().val,
  );

  FontSize get fontSize => FontSize.values.elementAt(
    preferences.singleWhereType<FontSizePreference>().val,
  );

  Font get font =>
      Font.values.elementAt(preferences.singleWhereType<FontPreference>().val);

  DateDisplayFormat get displayDateFormat => DateDisplayFormat.values.elementAt(
    preferences.singleWhereType<DateFormatPreference>().val,
  );

  SlideAction get leadingAction => SlideAction.values.elementAt(
    preferences.singleWhereType<LeadingActionPreference>().val,
  );

  SlideAction get secondaryAction => SlideAction.values.elementAt(
    preferences.singleWhereType<SecondaryActionPreference>().val,
  );

  SlideAction get trailingAction => SlideAction.values.elementAt(
    preferences.singleWhereType<TrailingActionPreference>().val,
  );

  ItemMenuConfiguration get itemMenuConfiguration =>
      ItemMenuConfiguration.fromString(
        preferences.singleWhereType<ItemMenuActionsPreference>().val,
      );

  List<ItemMenuAction> get itemMenuActions => itemMenuConfiguration.order;

  List<ItemMenuAction> get enabledItemMenuActions =>
      itemMenuConfiguration.enabledActions;

  @override
  List<Object?> get props => <Object?>[
    ...preferences.map<dynamic>((Preference<dynamic> e) => e.val),
    status,
  ];
}
