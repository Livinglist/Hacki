import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _Preferences extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _Filters extends MockCubit<FilterState> implements FilterCubit {}

class _Hidden extends MockCubit<HideState> implements HideCubit {}

class _Offline extends Mock implements OfflineRepository {}

class _Web extends Mock implements HackerNewsWebRepository {}

class _History extends Mock implements HistoryRepository {}

void main() {
  late StoriesBloc bloc;
  late StreamController<PreferenceState> changes;
  late PreferenceState preferences;
  late MockHackerNewsRepository api;
  late _Web web;
  late _Offline offline;

  setUpAll(() => registerFallbackValue(StoryType.top));

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    preferences = PreferenceState.init().copyWithPreference(
      TabOrderPreference.fromTabs(const <StoryType>[
        StoryType.pool,
        StoryType.top,
        StoryType.highlights,
        StoryType.bestComments,
        StoryType.noobComments,
      ]),
    );
    changes = StreamController<PreferenceState>.broadcast();
    final _Preferences settings = _Preferences();
    final _Filters filters = _Filters();
    final _Hidden hidden = _Hidden();
    final _History history = _History();
    final MockPreferenceRepository repository = MockPreferenceRepository();
    api = MockHackerNewsRepository();
    web = _Web();
    offline = _Offline();
    when(() => settings.state).thenAnswer((_) => preferences);
    when(() => settings.stream).thenAnswer((_) => changes.stream);
    when(repository.getDownloadTimestamp).thenAnswer((_) async => null);
    when(
      () => repository.setDownloadTimestamp(timestamp: any(named: 'timestamp')),
    ).thenAnswer((_) async {});
    when(() => filters.state).thenReturn(FilterState.init());
    when(() => hidden.isHidden(any())).thenReturn(false);
    when(() => history.hasRead(any())).thenAnswer((_) async => false);
    when(
      () => api.fetchStoryIds(type: StoryType.top),
    ).thenAnswer((_) async => List<int>.generate(31, (int i) => i));
    when(
      () => api.fetchStoriesStream(
        ids: any(named: 'ids'),
        sequential: any(named: 'sequential'),
      ),
    ).thenAnswer((_) => const Stream<Story>.empty());
    when(() => web.hasNextPage(any())).thenReturn(true);
    when(
      () => web.fetchStoriesStream(any(), page: any(named: 'page')),
    ).thenAnswer(
      (Invocation call) => Stream<Story>.value(
        Story.fromJson(<String, dynamic>{'id': call.namedArguments[#page]}),
      ),
    );
    bloc = StoriesBloc(
      preferenceCubit: settings,
      filterCubit: filters,
      hideCubit: hidden,
      offlineRepository: offline,
      hackerNewsRepository: api,
      hackerNewsWebRepository: web,
      historyRepository: history,
      preferenceRepository: repository,
    );
  });

  tearDown(() async {
    await bloc.close();
    await changes.close();
    await locator.reset();
  });

  Future<void> initialize() async {
    bloc.add(StoriesInitialize());
    await bloc.stream.firstWhere(
      (StoriesState state) =>
          state.statusByType[StoryType.top] == Status.success &&
          state.statusByType[StoryType.pool] == Status.success,
    );
  }

  test(
    'only selected story feeds load, using web for Pool even in API mode',
    () async {
      preferences = preferences.copyWithPreference(
        HackerNewsDataSourcePreference(val: HackerNewsDataSource.api.index),
      );
      await initialize();
      expect(bloc.state.dataSource, HackerNewsDataSource.api);
      expect(
        bloc.state.statusByType.keys,
        unorderedEquals(<StoryType>[StoryType.pool, StoryType.top]),
      );
      verify(() => api.fetchStoryIds(type: StoryType.top)).called(1);
      verifyNever(() => api.fetchStoryIds(type: any(named: 'type')));

      when(() => web.hasNextPage(StoryType.pool)).thenReturn(false);
      bloc.add(StoriesLoadMore(type: StoryType.pool));
      await bloc.stream.firstWhere(
        (StoriesState s) => s.exhaustedTypes.contains(StoryType.pool),
      );
      expect(
        bloc.state.storiesByType[StoryType.pool]!.map(
          (Story story) => story.id,
        ),
        <int>[1, 2],
      );

      when(() => web.hasNextPage(StoryType.pool)).thenReturn(true);
      bloc.add(StoriesRefresh(type: StoryType.pool));
      await bloc.stream.firstWhere(
        (StoriesState s) => s.statusByType[StoryType.pool] == Status.success,
      );
      expect(bloc.state.exhaustedTypes, isNot(contains(StoryType.pool)));
      expect(bloc.state.storiesByType[StoryType.pool], hasLength(1));
      verify(() => web.fetchStoriesStream(StoryType.pool, page: 1)).called(2);
      verifyNever(() => api.fetchStoryIds(type: StoryType.pool));
    },
  );

  test(
    'reordering preserves loaded feeds and a replacement loads immediately',
    () async {
      await initialize();
      preferences = preferences.copyWithPreference(
        TabOrderPreference.fromTabs(preferences.tabs.reversed),
      );
      changes.add(preferences);
      preferences = preferences.copyWithPreference(
        TabOrderPreference.fromTabs(
          preferences.tabs.map(
            (StoryType type) => type == StoryType.top ? StoryType.active : type,
          ),
        ),
      );
      changes.add(preferences);
      await bloc.stream.firstWhere(
        (StoriesState s) => s.statusByType[StoryType.active] == Status.success,
      );
      verify(() => web.fetchStoriesStream(StoryType.pool, page: 1)).called(1);
      verify(() => web.fetchStoriesStream(StoryType.top, page: 1)).called(1);
      verify(() => web.fetchStoriesStream(StoryType.active, page: 1)).called(1);
    },
  );

  test('a failed web-only page can retry without an API fallback', () async {
    await initialize();
    when(
      () => web.fetchStoriesStream(StoryType.pool, page: 2),
    ).thenAnswer((_) => Stream<Story>.error(RateLimitedException(429)));
    bloc.add(StoriesLoadMore(type: StoryType.pool));
    await bloc.stream.firstWhere(
      (StoriesState s) => s.statusByType[StoryType.pool] == Status.failure,
    );
    expect(bloc.state.currentPageByType[StoryType.pool], 1);
    when(
      () => web.fetchStoriesStream(StoryType.pool, page: 2),
    ).thenAnswer((_) => const Stream<Story>.empty());
    bloc.add(StoriesLoadMore(type: StoryType.pool));
    await bloc.stream.firstWhere(
      (StoriesState s) => s.statusByType[StoryType.pool] == Status.success,
    );
    verify(() => web.fetchStoriesStream(StoryType.pool, page: 2)).called(2);
    verifyNever(() => api.fetchStoryIds(type: StoryType.pool));
  });

  test('supported feeds keep API pagination after a web fallback', () async {
    preferences = preferences.copyWithPreference(
      HackerNewsDataSourcePreference(val: HackerNewsDataSource.web.index),
    );
    when(
      () => web.fetchStoriesStream(StoryType.top, page: 1),
    ).thenAnswer((_) => Stream<Story>.error(RateLimitedException(429)));
    await initialize();
    bloc.add(StoriesLoadMore(type: StoryType.top));
    await bloc.stream.firstWhere(
      (StoriesState s) => s.exhaustedTypes.contains(StoryType.top),
    );
    verify(() => api.fetchStoriesStream(ids: <int>[30])).called(1);
    verifyNever(() => web.fetchStoriesStream(StoryType.top, page: 2));
  });

  test(
    'offline downloads obtain web-only IDs from the selected lists',
    () async {
      preferences = preferences.copyWithPreference(
        TabOrderPreference.fromTabs(
          preferences.tabs.map(
            (StoryType type) => type == StoryType.top ? StoryType.active : type,
          ),
        ),
      );
      when(
        () => web.fetchStoryIds(StoryType.pool),
      ).thenAnswer((_) async => <int>[123]);
      when(
        () => web.fetchStoryIds(StoryType.active),
      ).thenAnswer((_) async => <int>[456]);
      when(() => offline.deleteAllStoryIds()).thenAnswer((_) async => 0);
      when(() => offline.deleteAllStories()).thenAnswer((_) async => 0);
      when(() => offline.deleteAllComments()).thenAnswer((_) async => 0);
      when(() => offline.deleteAllWebPages()).thenAnswer((_) async => 0);
      when(
        () => offline.cacheStoryIds(type: StoryType.pool, ids: <int>[123]),
      ).thenAnswer((_) async {});
      when(
        () => offline.cacheStoryIds(type: StoryType.active, ids: <int>[456]),
      ).thenAnswer((_) async {});
      when(() => api.fetchStory(id: 123)).thenAnswer((_) async => null);
      when(() => api.fetchStory(id: 456)).thenAnswer((_) async => null);
      bloc.add(StoriesDownload(includingWebPage: false));
      await bloc.stream.firstWhere(
        (StoriesState s) => s.downloadStatus == StoriesDownloadStatus.finished,
      );
      verify(
        () => offline.cacheStoryIds(type: StoryType.pool, ids: <int>[123]),
      ).called(1);
      verify(
        () => offline.cacheStoryIds(type: StoryType.active, ids: <int>[456]),
      ).called(1);
      verifyNever(() => api.fetchStoryIds(type: any(named: 'type')));
    },
  );
}
