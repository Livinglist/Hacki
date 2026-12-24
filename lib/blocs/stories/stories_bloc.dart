import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:intl/intl.dart';
import 'package:responsive_builder/responsive_builder.dart';
import 'package:rxdart/rxdart.dart';

part 'stories_event.dart';

part 'stories_state.dart';

class StoriesBloc extends Bloc<StoriesEvent, StoriesState> with Loggable {
  StoriesBloc({
    required PreferenceCubit preferenceCubit,
    required FilterCubit filterCubit,
    required HideCubit hideCubit,
    OfflineRepository? offlineRepository,
    HackerNewsRepository? hackerNewsRepository,
    HackerNewsWebRepository? hackerNewsWebRepository,
    HistoryRepository? historyRepository,
    PreferenceRepository? preferenceRepository,
  }) : _preferenceCubit = preferenceCubit,
       _filterCubit = filterCubit,
       _hideCubit = hideCubit,
       _offlineRepository =
           offlineRepository ?? locator.get<OfflineRepository>(),
       _hackerNewsRepository =
           hackerNewsRepository ?? locator.get<HackerNewsRepository>(),
       _hackerNewsWebRepository =
           hackerNewsWebRepository ?? locator.get<HackerNewsWebRepository>(),
       _historyRepository =
           historyRepository ?? locator.get<HistoryRepository>(),
       _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       super(const StoriesState.init()) {
    on<LoadStories>(onLoadStories, transformer: concurrent());
    on<StoriesInitialize>(onInitialize);
    on<StoriesRefresh>(onRefresh);
    on<StoriesLoadMore>(onLoadMore);
    on<StoryLoaded>(onStoryLoaded, transformer: sequential());
    on<StoryRead>(onStoryRead);
    on<StoryUnread>(onStoryUnread);
    on<StoriesDownload>(onDownload);
    on<StoriesCancelDownload>(onCancelDownload);
    on<StoryDownloaded>(onStoryDownloaded);
    on<StoriesEnterOfflineMode>(onEnterOfflineMode);
    on<StoriesExitOfflineMode>(onExitOfflineMode);
    on<ClearAllReadStories>(onClearAllReadStories);
    on<UpdateMaxOfflineStoriesCount>(onUpdateMaxOfflineStoriesCount);
    on<ClearMaxOfflineStoriesCount>(onClearMaxOfflineStoriesCount);

    _preferenceStatusSubscription = _preferenceCubit.stream
        .startWith(_preferenceCubit.state)
        .where((PreferenceState s) => s.status.isSuccessful)
        .take(1)
        .listen((_) => add(StoriesInitialize(startup: true)));
  }

  final PreferenceCubit _preferenceCubit;
  final FilterCubit _filterCubit;
  final HideCubit _hideCubit;
  final OfflineRepository _offlineRepository;
  final HackerNewsRepository _hackerNewsRepository;
  final HackerNewsWebRepository _hackerNewsWebRepository;
  final HistoryRepository _historyRepository;
  final PreferenceRepository _preferenceRepository;
  DeviceScreenType? deviceScreenType;
  StreamSubscription<List<PreferenceState>>? _preferenceSubscription;
  late final StreamSubscription<PreferenceState> _preferenceStatusSubscription;
  final Map<StoryType, StreamSubscription<Story>> _storySubscriptions =
      <StoryType, StreamSubscription<Story>>{};

  static const int _pageSize = 30;

  Future<void> onInitialize(
    StoriesInitialize event,
    Emitter<StoriesState> emit,
  ) async {
    final HackerNewsDataSource dataSource = _preferenceCubit.state.dataSource;
    logInfo('initializing stories from data source: $dataSource');
    logInfo('is starting up? ${event.startup}');

    for (final StreamSubscription<Story> s
        in _storySubscriptions.values.toList()) {
      await s.cancel();
    }
    _storySubscriptions.clear();

    final int? downloadTimestamp = await _getDownloadTimestamp();

    emit(
      const StoriesState.init().copyWith(
        downloadStatus: state.downloadStatus,
        storiesDownloaded: state.storiesDownloaded,
        storiesToBeDownloaded: state.storiesToBeDownloaded,
        isOfflineReading: state.isOfflineReading,
        dataSource: dataSource,
        downloadTimestamp: downloadTimestamp,
      ),
    );

    if (event.startup) {
      final List<ConnectivityResult> status = await Connectivity()
          .checkConnectivity();
      logInfo('network status: $status');
      if (status.contains(ConnectivityResult.none)) {
        logInfo('no network connection, entering offline mode.');
        add(StoriesEnterOfflineMode());
        return;
      }
    }

    final PreferenceState preferences = _preferenceCubit.state;
    for (final StoryType type in preferences.tabs) {
      if (type.isStoryList) add(LoadStories(type: type));
    }

    _preferenceSubscription ??= _preferenceCubit.stream
        .startWith(preferences)
        .pairwise()
        .listen((List<PreferenceState> pair) {
          if (pair.first.dataSource != pair.last.dataSource) {
            add(StoriesInitialize());
            return;
          }

          // Moving a tab keeps its loaded pages and pending requests. Only
          // changes in membership require cancelling or starting a feed.
          final Set<StoryType> previous = pair.first.tabs.toSet();
          final Set<StoryType> current = pair.last.tabs.toSet();
          for (final StoryType type in previous.difference(current)) {
            unawaited(_storySubscriptions.remove(type)?.cancel());
          }
          for (final StoryType type in current.difference(previous)) {
            if (type.isStoryList) add(LoadStories(type: type));
          }
        });
  }

  Future<void> onLoadStories(
    LoadStories event,
    Emitter<StoriesState> emit,
  ) async {
    if (state.dataSource == null) {
      logError('data source should not be null.');
    }

    final StoryType type = event.type;
    if (!type.isStoryList) return;
    emit(state.copyWithRefreshed(type: type));
    await _loadPage(type, 1, emit);
  }

  /// Starts loading one page from the offline cache, website or API.
  ///
  /// The subscription queues each [StoryLoaded] before [StoryLoadingCompleted]
  /// so the page finishes after the last story's read status is resolved.
  Future<void> _loadPage(
    StoryType type,
    int page,
    Emitter<StoriesState> emit, {
    bool fallback = false,
  }) async {
    final bool offline = state.isOfflineReading;
    // Once a web page falls back to the API, the web cursor can no longer
    // advance. Use the fetched IDs for subsequent pages until refresh.
    final bool useWeb =
        !offline &&
        (type.isWebOnly ||
            (!fallback &&
                state.dataSource == HackerNewsDataSource.web &&
                (state.storyIdsByType[type]?.isEmpty ?? true)));
    emit(state.copyWithCurrentPageUpdated(type: type, to: page));

    await _storySubscriptions.remove(type)?.cancel();
    if (!_preferenceCubit.state.tabs.contains(type)) return;

    void onError(Object error) {
      logError('($type) error loading page $page: $error');
      final bool retryWithApi =
          useWeb &&
          !type.isWebOnly &&
          (error is RateLimitedException ||
              error is RateLimitedWithFallbackException ||
              error is ParsingException);
      add(
        StoryLoadingCompleted(
          type: type,
          result: retryWithApi
              ? StoryPageResult.retryWithApi
              : StoryPageResult.failure,
        ),
      );
    }

    try {
      final Stream<Story> stories;
      final bool lastPage;
      if (useWeb) {
        lastPage = false;
        stories = _hackerNewsWebRepository
            .fetchStoriesStream(type, page: page)
            .where((Story story) => !_hideCubit.isHidden(story.id));
      } else {
        List<int>? ids = state.storyIdsByType[type];
        if (page == 1 || ids == null || ids.isEmpty) {
          ids = offline
              ? await _offlineRepository.getCachedStoryIds(type: type)
              : await _hackerNewsRepository.fetchStoryIds(type: type);
          if (!offline &&
              _preferenceCubit.state.isHideInsteadOfMarkingGrayEnabled) {
            ids = ids.where((int id) => !_hideCubit.isHidden(id)).toList();
          }
          if (!_preferenceCubit.state.tabs.contains(type)) return;
          emit(state.copyWithStoryIdsUpdated(type: type, to: ids));
        }
        final int lower = min(ids.length, _pageSize * (page - 1));
        final int upper = min(ids.length, lower + _pageSize);
        lastPage = upper == ids.length;
        final List<int> pageIds = ids.sublist(lower, upper);
        stories = offline
            ? _offlineRepository.getCachedStoriesStream(ids: pageIds)
            : _hackerNewsRepository.fetchStoriesStream(
                ids: pageIds,
                sequential: page == 1,
              );
      }

      _storySubscriptions[type] = stories.listen(
        (Story story) => add(StoryLoaded(story: story, type: type)),
        onError: onError,
        onDone: () {
          final bool exhausted =
              lastPage ||
              (useWeb && !_hackerNewsWebRepository.hasNextPage(type));
          add(
            StoryLoadingCompleted(
              type: type,
              result: exhausted
                  ? StoryPageResult.exhausted
                  : StoryPageResult.success,
            ),
          );
        },
        cancelOnError: true,
      );
    } catch (error) {
      onError(error);
    }
  }

  Future<void> onRefresh(
    StoriesRefresh event,
    Emitter<StoriesState> emit,
  ) async {
    if (!event.type.isStoryList ||
        state.statusByType[event.type] == Status.inProgress) {
      return;
    }

    emit(state.copyWithStatusUpdated(type: event.type, to: Status.inProgress));

    if (state.isOfflineReading) {
      emit(state.copyWithStatusUpdated(type: event.type, to: Status.success));
    } else {
      add(LoadStories(type: event.type));
    }
  }

  Future<void> onLoadMore(
    StoriesLoadMore event,
    Emitter<StoriesState> emit,
  ) async {
    final StoryType type = event.type;

    if (!type.isStoryList ||
        state.statusByType[type] == Status.inProgress ||
        state.exhaustedTypes.contains(type)) {
      return;
    }

    emit(state.copyWithStatusUpdated(type: type, to: Status.inProgress));

    final int page = (state.currentPageByType[type] ?? 0) + 1;
    await _loadPage(type, page, emit, fallback: event.shouldUseApi);
  }

  Future<void> onStoryLoaded(
    StoryLoaded event,
    Emitter<StoriesState> emit,
  ) async {
    if (event is StoryLoadingCompleted) {
      final StoryType type = event.type;
      switch (event.result) {
        case StoryPageResult.failure:
        case StoryPageResult.retryWithApi:
          final bool retry = event.result == StoryPageResult.retryWithApi;
          // Load More increments the page before fetching. Roll it back so
          // either an automatic API retry or a user retry gets the same page.
          final int previousPage = (state.currentPageByType[type] ?? 1) - 1;
          emit(
            state
                .copyWithCurrentPageUpdated(type: type, to: previousPage)
                .copyWithStatusUpdated(
                  type: type,
                  to: retry ? Status.idle : Status.failure,
                ),
          );
          if (retry) add(StoriesLoadMore(type: type, shouldUseApi: true));
        case StoryPageResult.success:
        case StoryPageResult.exhausted:
          emit(
            state.copyWith(
              statusByType: <StoryType, Status>{
                ...state.statusByType,
                type: Status.success,
              },
              exhaustedTypes: event.result == StoryPageResult.exhausted
                  ? <StoryType>{...state.exhaustedTypes, type}
                  : null,
            ),
          );
      }
      return;
    }

    final Story story = event.story;
    if (state.storiesByType[event.type]
            ?.where((Story s) => s.id == story.id)
            .isNotEmpty ??
        false) {
      logDebug('story ${story.id} for ${event.type} already exists.');
      return;
    }
    final bool hasRead = await _historyRepository.hasRead(story.id);
    final bool hidden =
        _filterCubit.state.filtersUrl(story.url) ||
        _filterCubit.state.keywords.any((String keyword) {
          // Match word only.
          final RegExp regExp = RegExp('\\b($keyword)\\b');
          return regExp.hasMatch(story.title.toLowerCase()) ||
              regExp.hasMatch(story.text.toLowerCase());
        });

    emit(
      state.copyWithStoryAdded(
        type: event.type,
        story: story.copyWith(hidden: hidden),
        hasRead: hasRead,
      ),
    );
  }

  Future<void> onDownload(
    StoriesDownload event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWith(downloadStatus: StoriesDownloadStatus.downloading));

    try {
      // Collect IDs before clearing the previous download. A reader can
      // select five tabs that contain no stories at all.
      final Map<StoryType, List<int>> idsByType = <StoryType, List<int>>{};
      for (final StoryType type in _preferenceCubit.state.tabs) {
        if (!type.isStoryList) continue;
        idsByType[type] = type.isWebOnly
            ? await _hackerNewsWebRepository.fetchStoryIds(type)
            : await _hackerNewsRepository.fetchStoryIds(type: type);
        if (state.downloadStatus == StoriesDownloadStatus.canceled) return;
      }

      // Give stories with discussions priority over the newest submissions.
      final Set<int> prioritizedIds = <int>{
        for (final MapEntry<StoryType, List<int>> entry in idsByType.entries)
          if (entry.key != StoryType.latest) ...entry.value,
      };
      final Set<int> latestIds = <int>{...?idsByType[StoryType.latest]};
      if (prioritizedIds.isEmpty) {
        prioritizedIds.addAll(latestIds);
        latestIds.clear();
      }
      if (prioritizedIds.isEmpty) {
        emit(state.copyWith(downloadStatus: StoriesDownloadStatus.failure));
        return;
      }

      await _offlineRepository.deleteAllStoryIds();
      await _offlineRepository.deleteAllStories();
      await _offlineRepository.deleteAllComments();
      await _offlineRepository.deleteAllWebPages();
      for (final MapEntry<StoryType, List<int>> entry in idsByType.entries) {
        await _offlineRepository.cacheStoryIds(
          type: entry.key,
          ids: entry.value,
        );
      }

      final int count = min(
        state.maxOfflineStoriesCount?.count ?? prioritizedIds.length,
        prioritizedIds.length,
      );
      emit(state.copyWith(storiesDownloaded: 0, storiesToBeDownloaded: count));
      await fetchAndCacheStories(
        prioritizedIds.take(count),
        includingWebPage: event.includingWebPage,
        isPrioritized: true,
      );

      final int timestamp = DateTime.now().millisecondsSinceEpoch;
      emit(state.copyWith(downloadTimestamp: timestamp));
      await _saveDownloadTimestamp(timestamp);

      await fetchAndCacheStories(
        latestIds,
        includingWebPage: event.includingWebPage,
        isPrioritized: false,
      );
    } catch (error) {
      logError('Error downloading stories: $error');
      emit(state.copyWith(downloadStatus: StoriesDownloadStatus.failure));
    }
  }

  Future<void> onCancelDownload(
    StoriesCancelDownload event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWith(downloadStatus: StoriesDownloadStatus.canceled));
  }

  Future<void> fetchAndCacheStories(
    Iterable<int> ids, {
    required bool includingWebPage,
    required bool isPrioritized,
  }) async {
    final List<StreamSubscription<Comment>> downloadStreams =
        <StreamSubscription<Comment>>[];
    for (final int id in ids) {
      if (state.downloadStatus == StoriesDownloadStatus.canceled) {
        logDebug('aborting downloading');

        for (final StreamSubscription<Comment> stream in downloadStreams) {
          await stream.cancel();
        }

        logDebug('deleting downloaded contents');
        await _offlineRepository.deleteAllStoryIds();
        await _offlineRepository.deleteAllStories();
        await _offlineRepository.deleteAllComments();
        break;
      } else if (state.downloadStatus == StoriesDownloadStatus.finished) {
        logDebug(
          'download status is finished, abort fetching stories and comments',
        );
        for (final StreamSubscription<Comment> stream in downloadStreams) {
          await stream.cancel();
        }
        return;
      }

      logDebug('fetching story $id');
      final Story? story = await _hackerNewsRepository.fetchStory(id: id);
      logDebug('fetched story $id');

      if (story == null) {
        if (isPrioritized) {
          add(StoryDownloaded(skipped: true));
        }
        continue;
      }

      if (story.kids.isEmpty) {
        if (isPrioritized) {
          add(StoryDownloaded(skipped: true));
        }
        continue;
      }

      await _offlineRepository.cacheStory(story: story);

      if (story.url.isNotEmpty && includingWebPage) {
        logInfo('downloading ${story.url}');
        await _offlineRepository.cacheUrl(url: story.url);
      }

      /// Not awaiting the completion of comments stream because otherwise
      /// it's going to take forever to finish downloading all the stories
      /// since we need to make a single http call for each comment.
      ///
      /// In other words, we are prioritizing the story itself instead of
      /// the comments in the story.
      late final StreamSubscription<Comment>? downloadStream;
      logDebug('start fetching comments for story ${story.id}');
      downloadStream =
          _hackerNewsRepository
              .fetchAllChildrenComments(ids: story.kids)
              .whereType<Comment>()
              .listen((Comment comment) {
                if (state.downloadStatus == StoriesDownloadStatus.canceled) {
                  logDebug('aborting downloading from comments stream');
                  downloadStream?.cancel();
                  return;
                } else if (state.downloadStatus ==
                    StoriesDownloadStatus.finished) {
                  logDebug(
                    '''A download status is finished, abort fetching stories and comments''',
                  );
                  for (final StreamSubscription<Comment> stream
                      in downloadStreams) {
                    stream.cancel();
                  }
                  return;
                }

                logDebug('fetched comment ${comment.id}');
                unawaited(_offlineRepository.cacheComment(comment: comment));
              })
            ..onDone(() {
              logDebug(
                '''finished downloading story ${story.id} with ${story.descendants} comments''',
              );
              add(StoryDownloaded(skipped: false));
            });

      downloadStreams.add(downloadStream);
    }
  }

  void onStoryDownloaded(StoryDownloaded event, Emitter<StoriesState> emit) {
    if (event.skipped) {
      final int updatedStoriesToBeDownloaded = state.storiesToBeDownloaded - 1;

      emit(
        state.copyWith(
          storiesToBeDownloaded: updatedStoriesToBeDownloaded,
          downloadStatus:
              updatedStoriesToBeDownloaded == 0 ||
                  updatedStoriesToBeDownloaded == state.storiesDownloaded ||
                  state.storiesDownloaded >=
                      (state.maxOfflineStoriesCount?.count ?? 1000)
              ? StoriesDownloadStatus.finished
              : null,
        ),
      );
    } else {
      final int updatedStoriesDownloaded = state.storiesDownloaded + 1;
      final int updatedStoriesToBeDownloaded =
          updatedStoriesDownloaded > state.storiesToBeDownloaded
          ? state.storiesToBeDownloaded + 1
          : state.storiesToBeDownloaded;

      emit(
        state.copyWith(
          storiesDownloaded: updatedStoriesDownloaded,
          storiesToBeDownloaded: updatedStoriesToBeDownloaded,
          downloadStatus:
              updatedStoriesToBeDownloaded == 0 ||
                  updatedStoriesToBeDownloaded == updatedStoriesDownloaded ||
                  updatedStoriesDownloaded >=
                      (state.maxOfflineStoriesCount?.count ?? 1000)
              ? StoriesDownloadStatus.finished
              : null,
        ),
      );
    }
  }

  Future<void> onExitOfflineMode(
    StoriesExitOfflineMode event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWith(isOfflineReading: false));
    add(StoriesInitialize());
  }

  Future<void> onEnterOfflineMode(
    StoriesEnterOfflineMode event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWith(isOfflineReading: true));
    add(StoriesInitialize());
  }

  Future<void> onUpdateMaxOfflineStoriesCount(
    UpdateMaxOfflineStoriesCount event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWith(maxOfflineStoriesCount: event.count));
  }

  Future<void> onClearMaxOfflineStoriesCount(
    ClearMaxOfflineStoriesCount event,
    Emitter<StoriesState> emit,
  ) async {
    emit(state.copyWithMaxOfflineStoriesCountReset());
  }

  Future<void> onStoryRead(StoryRead event, Emitter<StoriesState> emit) async {
    unawaited(_historyRepository.saveReadStoryId(event.story.id));

    emit(
      state.copyWith(
        readStoriesIds: <int>{...state.readStoriesIds, event.story.id},
      ),
    );
  }

  Future<void> onStoryUnread(
    StoryUnread event,
    Emitter<StoriesState> emit,
  ) async {
    unawaited(_historyRepository.removeReadStoryId(event.story.id));

    emit(
      state.copyWith(
        readStoriesIds: <int>{...state.readStoriesIds}..remove(event.story.id),
      ),
    );
  }

  Future<void> onClearAllReadStories(
    ClearAllReadStories event,
    Emitter<StoriesState> emit,
  ) async {
    unawaited(_historyRepository.clearAllReadStoryIds());

    emit(state.copyWith(readStoriesIds: <int>{}));
  }

  bool hasRead(Story story) => state.readStoriesIds.contains(story.id);

  @override
  Future<void> close() async {
    await _preferenceSubscription?.cancel();
    await _preferenceStatusSubscription.cancel();
    for (final StreamSubscription<Story> s in _storySubscriptions.values) {
      await s.cancel();
    }
    await super.close();
  }

  @override
  String get logIdentifier => 'StoriesBloc';
}

extension on StoriesBloc {
  Future<void> _saveDownloadTimestamp(int timestamp) async {
    await _preferenceRepository.setDownloadTimestamp(timestamp: timestamp);
  }

  Future<int?> _getDownloadTimestamp() async {
    final int? timestamp = await _preferenceRepository.getDownloadTimestamp();
    return timestamp;
  }
}
