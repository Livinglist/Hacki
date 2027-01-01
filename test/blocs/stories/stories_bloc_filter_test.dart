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

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockFilterCubit extends MockCubit<FilterState> implements FilterCubit {}

class _MockHideCubit extends MockCubit<HideState> implements HideCubit {}

class _MockOfflineRepository extends Mock implements OfflineRepository {}

class _MockHackerNewsWebRepository extends Mock
    implements HackerNewsWebRepository {}

class _MockHistoryRepository extends Mock implements HistoryRepository {}

Story _story(int id, {String url = '', String title = '', String text = ''}) {
  return Story.fromJson(<String, dynamic>{
    'id': id,
    'url': url,
    'title': title,
    'text': text,
  });
}

void main() {
  late StoriesBloc bloc;
  late _MockPreferenceCubit preferences;
  late _MockFilterCubit filters;
  late _MockHideCubit hidden;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    filters = _MockFilterCubit();
    hidden = _MockHideCubit();
    final _MockHistoryRepository history = _MockHistoryRepository();
    when(
      () => preferences.stream,
    ).thenAnswer((_) => const Stream<PreferenceState>.empty());
    when(() => filters.state).thenReturn(
      const FilterState(
        keywords: <String>{'keyword'},
        domains: <String>{'example.com'},
      ),
    );
    when(() => history.hasRead(any())).thenAnswer((_) async => false);
    bloc = StoriesBloc(
      preferenceCubit: preferences,
      filterCubit: filters,
      hideCubit: hidden,
      offlineRepository: _MockOfflineRepository(),
      hackerNewsRepository: MockHackerNewsRepository(),
      hackerNewsWebRepository: _MockHackerNewsWebRepository(),
      historyRepository: history,
      preferenceRepository: MockPreferenceRepository(),
    );
  });

  tearDown(() async {
    await bloc.close();
    await preferences.close();
    await filters.close();
    await hidden.close();
    await locator.reset();
  });

  test('loaded stories combine domain and existing keyword filters', () async {
    final List<Story> stories = <Story>[
      _story(1, url: 'https://example.com/story'),
      _story(2, url: 'https://news.example.com/story'),
      _story(3, url: 'https://notexample.com/story'),
      _story(4, url: 'https://other.com/example.com'),
      _story(5, title: 'Ask HN: a KEYWORD question'),
      _story(6, text: 'A keyword in the body'),
      _story(7, title: 'An ordinary text post'),
      _story(8, url: 'https://[malformed'),
    ];
    final Future<StoriesState> loaded = bloc.stream.firstWhere(
      (StoriesState state) =>
          state.storiesByType[StoryType.top]!.length == stories.length,
    );
    for (final Story story in stories) {
      bloc.add(StoryLoaded(story: story, type: StoryType.top));
    }

    final StoriesState state = await loaded;
    expect(
      state.storiesByType[StoryType.top]!
          .where((Story story) => story.hidden)
          .map((Story story) => story.id),
      <int>[1, 2, 5, 6],
    );
  });
}
