part of 'stories_bloc.dart';

enum StoriesDownloadStatus { idle, downloading, finished, failure, canceled }

extension StoriesStateExtension on StoriesState {
  String? get downloadDateTime {
    if (downloadTimestamp == null) return null;
    final DateTime datetime = DateTime.fromMillisecondsSinceEpoch(
      downloadTimestamp!,
    );
    return DateFormat.yMd(L10n.current.localeName).add_Hm().format(datetime);
  }
}

class StoriesState extends Equatable {
  const StoriesState({
    required this.storiesByType,
    required this.storyIdsByType,
    required this.statusByType,
    required this.currentPageByType,
    required this.exhaustedTypes,
    required this.readStoriesIds,
    required this.isOfflineReading,
    required this.downloadStatus,
    required this.storiesDownloaded,
    required this.storiesToBeDownloaded,
    required this.downloadTimestamp,
    required this.maxOfflineStoriesCount,
    required this.dataSource,
  });

  const StoriesState.init({
    this.storiesByType = const <StoryType, List<Story>>{},
    this.storyIdsByType = const <StoryType, List<int>>{},
    this.statusByType = const <StoryType, Status>{},
    this.currentPageByType = const <StoryType, int>{},
    this.exhaustedTypes = const <StoryType>{},
  }) : isOfflineReading = false,
       downloadStatus = StoriesDownloadStatus.idle,
       readStoriesIds = const <int>{},
       storiesDownloaded = 0,
       storiesToBeDownloaded = 0,
       downloadTimestamp = null,
       maxOfflineStoriesCount = null,
       dataSource = null;

  final Map<StoryType, List<Story>> storiesByType;
  final Map<StoryType, List<int>> storyIdsByType;
  final Map<StoryType, Status> statusByType;
  final Map<StoryType, int> currentPageByType;

  /// Lists that reached their last page, until refreshed.
  ///
  /// Web lists end when the More link disappears. Offline and API lists
  /// end when the last batch of IDs has been processed.
  final Set<StoryType> exhaustedTypes;
  final Set<int> readStoriesIds;
  final StoriesDownloadStatus downloadStatus;
  final bool isOfflineReading;
  final int storiesDownloaded;
  final int storiesToBeDownloaded;
  final int? downloadTimestamp;
  final MaxOfflineStoriesCount? maxOfflineStoriesCount;
  final HackerNewsDataSource? dataSource;

  StoriesState copyWith({
    Map<StoryType, List<Story>>? storiesByType,
    Map<StoryType, List<int>>? storyIdsByType,
    Map<StoryType, Status>? statusByType,
    Map<StoryType, int>? currentPageByType,
    Set<StoryType>? exhaustedTypes,
    Set<int>? readStoriesIds,
    StoriesDownloadStatus? downloadStatus,
    bool? isOfflineReading,
    int? storiesDownloaded,
    int? storiesToBeDownloaded,
    int? downloadTimestamp,
    MaxOfflineStoriesCount? maxOfflineStoriesCount,
    HackerNewsDataSource? dataSource,
  }) {
    return StoriesState(
      storiesByType: storiesByType ?? this.storiesByType,
      storyIdsByType: storyIdsByType ?? this.storyIdsByType,
      statusByType: statusByType ?? this.statusByType,
      currentPageByType: currentPageByType ?? this.currentPageByType,
      exhaustedTypes: exhaustedTypes ?? this.exhaustedTypes,
      readStoriesIds: readStoriesIds ?? this.readStoriesIds,
      isOfflineReading: isOfflineReading ?? this.isOfflineReading,
      downloadStatus: downloadStatus ?? this.downloadStatus,
      storiesDownloaded: storiesDownloaded ?? this.storiesDownloaded,
      storiesToBeDownloaded:
          storiesToBeDownloaded ?? this.storiesToBeDownloaded,
      downloadTimestamp: downloadTimestamp ?? this.downloadTimestamp,
      dataSource: dataSource ?? this.dataSource,
      maxOfflineStoriesCount:
          maxOfflineStoriesCount ?? this.maxOfflineStoriesCount,
    );
  }

  StoriesState copyWithMaxOfflineStoriesCountReset() {
    return StoriesState(
      storiesByType: storiesByType,
      storyIdsByType: storyIdsByType,
      statusByType: statusByType,
      currentPageByType: currentPageByType,
      exhaustedTypes: exhaustedTypes,
      readStoriesIds: readStoriesIds,
      isOfflineReading: isOfflineReading,
      downloadStatus: downloadStatus,
      storiesDownloaded: storiesDownloaded,
      storiesToBeDownloaded: storiesToBeDownloaded,
      downloadTimestamp: downloadTimestamp,
      dataSource: dataSource,
      maxOfflineStoriesCount: null,
    );
  }

  StoriesState copyWithStoryAdded({
    required StoryType type,
    required Story story,
    required bool hasRead,
  }) {
    final Map<StoryType, List<Story>> newMap = Map<StoryType, List<Story>>.from(
      storiesByType,
    );
    newMap[type] = <Story>[...?newMap[type], story];
    return copyWith(
      storiesByType: newMap,
      readStoriesIds: <int>{...readStoriesIds, if (hasRead) story.id},
    );
  }

  StoriesState copyWithStoryIdsUpdated({
    required StoryType type,
    required List<int> to,
  }) {
    final Map<StoryType, List<int>> newMap = Map<StoryType, List<int>>.from(
      storyIdsByType,
    );
    newMap[type] = to;
    return copyWith(storyIdsByType: newMap);
  }

  StoriesState copyWithStatusUpdated({
    required StoryType type,
    required Status to,
  }) {
    final Map<StoryType, Status> newMap = Map<StoryType, Status>.from(
      statusByType,
    );
    newMap[type] = to;
    return copyWith(statusByType: newMap);
  }

  StoriesState copyWithCurrentPageUpdated({
    required StoryType type,
    required int to,
  }) {
    final Map<StoryType, int> newMap = Map<StoryType, int>.from(
      currentPageByType,
    );
    newMap[type] = to;
    return copyWith(currentPageByType: newMap);
  }

  StoriesState copyWithRefreshed({required StoryType type}) {
    final Map<StoryType, List<Story>> newStoriesMap =
        Map<StoryType, List<Story>>.from(storiesByType);
    newStoriesMap[type] = <Story>[];
    final Map<StoryType, List<int>> newStoryIdsMap =
        Map<StoryType, List<int>>.from(storyIdsByType);
    newStoryIdsMap[type] = <int>[];
    final Map<StoryType, Status> newStatusMap = Map<StoryType, Status>.from(
      statusByType,
    );
    newStatusMap[type] = Status.inProgress;
    final Map<StoryType, int> newCurrentPageMap = Map<StoryType, int>.from(
      currentPageByType,
    );
    newCurrentPageMap[type] = 0;
    return copyWith(
      storiesByType: newStoriesMap,
      storyIdsByType: newStoryIdsMap,
      statusByType: newStatusMap,
      currentPageByType: newCurrentPageMap,
      exhaustedTypes: <StoryType>{...exhaustedTypes}..remove(type),
    );
  }

  @override
  List<Object?> get props => <Object?>[
    storiesByType,
    storyIdsByType,
    statusByType,
    currentPageByType,
    exhaustedTypes,
    readStoriesIds,
    isOfflineReading,
    downloadStatus,
    storiesDownloaded,
    storiesToBeDownloaded,
    downloadTimestamp,
    dataSource,
    maxOfflineStoriesCount,
  ];
}
