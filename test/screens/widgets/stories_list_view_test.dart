import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements Storage {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockSplitViewCubit extends MockCubit<SplitViewState>
    implements SplitViewCubit {}

void main() {
  final Story story = Story.fromJson(const <String, dynamic>{
    'id': 42,
    'type': 'story',
    'title': 'A story',
    'by': 'alice',
  });
  final Story ask = Story.fromJson(const <String, dynamic>{
    'id': 43,
    'type': 'story',
    'title': 'Ask HN: A question',
    'by': 'bob',
  });
  final StoriesState initial = StoriesState.init(
    storiesByType: <StoryType, List<Story>>{
      StoryType.top: <Story>[story],
    },
    currentPageByType: const <StoryType, int>{StoryType.top: 1},
  );
  final PreferenceState disabled = PreferenceState.init()
      .copyWithPreference(const RichStoryTilePreference(val: false))
      .copyWithPreference(const FaviconModePreference(val: false))
      .copyWith(status: Status.success);
  final PreferenceState enabled = disabled.copyWithPreference(
    const HideStoryInsteadOfMarkingGray(val: true),
  );
  late _MockPreferenceCubit preferences;
  late StreamController<PreferenceState> changes;
  late StreamController<StoriesState> updates;
  late _MockStorage storage;

  setUp(() {
    storage = _MockStorage();
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    preferences = _MockPreferenceCubit();
    changes = StreamController<PreferenceState>.broadcast();
    whenListen(preferences, changes.stream, initialState: disabled);
    updates = StreamController<StoriesState>.broadcast(sync: true);
  });

  tearDown(() async {
    await updates.close();
    await changes.close();
    await preferences.close();
  });

  test(
    'restores hidden stories while preferences load and resets on disable',
    () async {
      when(() => storage.read(any())).thenReturn(<String, dynamic>{
        'storyIds': <int>[story.id],
      });
      final HideCubit hide = HideCubit(preferenceCubit: preferences);
      addTearDown(hide.close);

      changes
        ..add(disabled.copyWith(status: Status.inProgress))
        ..add(enabled);
      await Future<void>.delayed(Duration.zero);
      expect(hide.isHidden(story.id), isTrue);

      changes.add(disabled);
      await Future<void>.delayed(Duration.zero);
      expect(hide.state.hiddenStoryIds, isEmpty);
    },
  );

  Future<void> pumpStories(WidgetTester tester) async {
    final _MockStoriesBloc stories = _MockStoriesBloc();
    whenListen(stories, updates.stream, initialState: initial);
    for (final Story item in <Story>[story, ask]) {
      when(
        () => stories.hasRead(item),
      ).thenAnswer((_) => stories.state.readStoriesIds.contains(item.id));
    }
    final _MockSplitViewCubit splitView = _MockSplitViewCubit();
    when(() => splitView.state).thenReturn(const SplitViewState.init());
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<StoriesBloc>.value(value: stories),
          BlocProvider<SplitViewCubit>.value(value: splitView),
          BlocProvider<HideCubit>(
            create: (_) => HideCubit(preferenceCubit: preferences),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StoriesListView(
              storyType: StoryType.top,
              header: const Text('Feed header'),
              onStoryTapped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    changes.add(enabled);
    await tester.pumpAndSettle();
  }

  testWidgets('Top skips Ask updates but reflects changes to its own stories', (
    WidgetTester tester,
  ) async {
    await pumpStories(tester);
    StoryTile tile() => tester.widget<StoryTile>(find.byType(StoryTile));
    final StoryTile original = tile();
    final StoriesState withAsk = initial.copyWithStoryAdded(
      type: StoryType.ask,
      story: ask,
      hasRead: false,
    );

    updates.add(withAsk);
    await tester.pump();
    expect(tile(), same(original));

    updates.add(withAsk.copyWith(readStoriesIds: <int>{ask.id}));
    await tester.pump();
    expect(tile(), same(original));

    updates.add(withAsk.copyWith(readStoriesIds: <int>{story.id}));
    await tester.pump();
    expect(tile().hasRead, isTrue);

    updates.add(withAsk);
    await tester.pump();
    expect(tile().hasRead, isFalse);

    updates.add(
      withAsk.copyWith(
        storiesByType: <StoryType, List<Story>>{
          ...withAsk.storiesByType,
          StoryType.top: <Story>[ask],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(tile().story, ask);
  });

  testWidgets(
    'updates the page button and offline header without new stories',
    (WidgetTester tester) async {
      await pumpStories(tester);
      changes.add(
        enabled.copyWithPreference(const ManualPaginationPreference(val: true)),
      );
      await tester.pumpAndSettle();

      final StoriesState loaded = initial.copyWithStatusUpdated(
        type: StoryType.top,
        to: Status.success,
      );
      updates.add(loaded);
      await tester.pumpAndSettle();
      expect(find.text('Load Page 2'), findsOneWidget);

      final StoriesState next = loaded.copyWithCurrentPageUpdated(
        type: StoryType.top,
        to: 2,
      );
      updates.add(next);
      await tester.pump();
      expect(find.text('Load Page 3'), findsOneWidget);

      final StoriesState exhausted = next.copyWith(
        exhaustedTypes: <StoryType>{StoryType.top},
      );
      updates.add(exhausted);
      await tester.pump();
      expect(find.text('Load Page 3'), findsNothing);
      expect(find.text('Feed header'), findsOneWidget);

      updates.add(exhausted.copyWith(isOfflineReading: true));
      await tester.pumpAndSettle();
      expect(find.text('Feed header'), findsNothing);
    },
  );

  testWidgets('the trash action hides a story immediately', (
    WidgetTester tester,
  ) async {
    await pumpStories(tester);
    await tester.drag(find.byType(StoryTile), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_sweep));
    await tester.pumpAndSettle();
    expect(find.byType(StoryTile), findsNothing);

    changes.add(disabled);
    await tester.pumpAndSettle();
    expect(find.byType(StoryTile), findsOneWidget);
  });

  testWidgets('swiping left hides a story without refreshing', (
    WidgetTester tester,
  ) async {
    await pumpStories(tester);
    final Rect tile = tester.getRect(find.byType(StoryTile));
    await tester.timedDragFrom(
      tile.centerRight - const Offset(8, 0),
      Offset(-tile.width * 0.9, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StoryTile), findsNothing);
    verify(
      () => storage.write(any(), <String, dynamic>{
        'storyIds': <int>[story.id],
      }),
    ).called(1);
  });
}
