import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/services.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../mocks/mocks.dart';

class _MockFilterCubit extends MockCubit<FilterState> implements FilterCubit {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockOfflineRepository extends Mock implements OfflineRepository {}

class _MockHackerNewsWebRepository extends Mock
    implements HackerNewsWebRepository {}

class _MockCollapseStateCacheRepository extends Mock
    implements CollapseStateCacheRepository {}

class _MockAppLifecycleService extends Mock implements AppLifecycleService {}

const int _storyId = 100000;
const int _commentCount = 80;
const double _viewportHeight = 600;
const double _short = 80;
const double _tall = 400;

/// Regression tests for a jump that lands correctly and is then moved by the
/// re-anchor in [CommentsCubit.scrollTo].
///
/// Re-centring the list on another item keeps the slivers' children, whose
/// cached layout offsets belong to the comments they held before. After the
/// reader has scrolled by hand for more than the cache extent, those offsets
/// no longer start at the centre item, and the list used to resolve them by
/// showing comments far above or below the jump target.
void main() {
  late CommentsCubit cubit;
  late StreamController<AppLifecycleState> lifecycle;
  late StreamController<PreferenceState> preferenceChanges;
  late Map<int, double> heights;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    preferenceChanges = StreamController<PreferenceState>.broadcast();
    heights = <int, double>{};
    final _MockFilterCubit filterCubit = _MockFilterCubit();
    when(() => filterCubit.state).thenReturn(FilterState.init());
    final _MockPreferenceCubit preferenceCubit = _MockPreferenceCubit();
    when(() => preferenceCubit.state).thenReturn(PreferenceState.init());
    when(
      () => preferenceCubit.stream,
    ).thenAnswer((_) => preferenceChanges.stream);
    final _MockAppLifecycleService appLifecycle = _MockAppLifecycleService();
    when(() => appLifecycle.stream).thenAnswer((_) => lifecycle.stream);
    final _MockCollapseStateCacheRepository collapseStates =
        _MockCollapseStateCacheRepository();
    when(
      () => collapseStates.saveStoryStates(any(), any()),
    ).thenAnswer((_) async {});

    cubit = CommentsCubit(
      filterCubit: filterCubit,
      preferenceCubit: preferenceCubit,
      isOfflineReading: false,
      item: Story.fromJson(const <String, dynamic>{
        'id': _storyId,
        'title': 'A thread',
        'by': 'author',
      }),
      defaultFetchMode: FetchMode.eager,
      defaultCommentsOrder: CommentsOrder.natural,
      commentCache: CommentCache(),
      offlineRepository: _MockOfflineRepository(),
      hackerNewsRepository: MockHackerNewsRepository(),
      hackerNewsWebRepository: _MockHackerNewsWebRepository(),
      collapseStateCacheRepository: collapseStates,
      appLifecycleService: appLifecycle,
    );
  });

  tearDown(() async {
    await cubit.close();
    await preferenceChanges.close();
    await lifecycle.close();
    await locator.reset();
  });

  /// One long reply chain, so every comment's ancestors are the comments
  /// above it, as listed by the Time Machine.
  void seedThread(double Function(int id) heightOf) {
    for (int id = 1; id <= _commentCount; id++) {
      heights[id] = heightOf(id);
    }
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[
          for (int id = 1; id <= _commentCount; id++)
            Comment.fromJson(<String, dynamic>{
              'id': id,
              'parent': id == 1 ? _storyId : id - 1,
              'by': 'someone',
              'text': 'Comment $id',
            }).copyWith(level: 0),
        ],
        status: CommentsStatus.allLoaded,
      ),
    );
  }

  Future<void> pumpThread(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, _viewportHeight));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationListener<ScrollNotification>(
            onNotification: cubit.onThreadScrollNotification,
            child: BlocBuilder<CommentsCubit, CommentsState>(
              bloc: cubit,
              buildWhen: (CommentsState previous, CommentsState current) =>
                  previous.comments != current.comments,
              builder: (BuildContext context, CommentsState state) {
                return ScrollablePositionedList.builder(
                  physics: const ClampingScrollPhysics(),
                  itemScrollController: cubit.itemScrollController,
                  itemPositionsListener: cubit.itemPositionsListener,
                  itemCount: state.comments.length + 2,
                  itemBuilder: (BuildContext context, int index) {
                    if (index == 0) return const SizedBox(height: 100);
                    if (index > state.comments.length) {
                      return const SizedBox(height: _viewportHeight);
                    }
                    final Comment comment = state.comments[index - 1];
                    return SizedBox(
                      height: heights[comment.id],
                      child: Text(comment.text),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }
  }

  /// Scrolls by hand, far enough for the list to drop the rows next to the
  /// item it is centred on.
  Future<void> dragBy(WidgetTester tester, double dy) async {
    const double step = 300;
    for (double moved = 0; moved < dy.abs(); moved += step) {
      await tester.drag(
        find.byType(ScrollablePositionedList),
        Offset(0, dy.sign * step),
      );
      await tester.pump();
    }
    await settle(tester);
  }

  Comment firstVisibleComment(WidgetTester tester) {
    for (final Comment comment in cubit.state.comments) {
      final Finder tile = find.text(comment.text);
      if (tile.evaluate().isEmpty) continue;
      final double top = tester.getTopLeft(tile).dy;
      if (top >= 0 && top < _viewportHeight) return comment;
    }
    fail('No comment is visible');
  }

  Future<void> jumpToAncestor(
    WidgetTester tester, {
    required int generations,
  }) async {
    final Comment origin = firstVisibleComment(tester);
    final Comment ancestor = cubit.state.comments.singleWhere(
      (Comment comment) => comment.id == origin.id - generations,
    );

    // What tapping a row of the Time Machine sheet does.
    final Future<void> jump = cubit.scrollToComment(ancestor, origin: origin);
    await settle(tester);
    await jump;
    await settle(tester);

    final Finder tile = find.text(ancestor.text);
    expect(
      tile,
      findsOneWidget,
      reason:
          'Comment ${ancestor.id} should be on screen, but the list shows '
          'comment ${firstVisibleComment(tester).id}',
    );
    expect(
      tester.getTopLeft(tile).dy,
      closeTo(_viewportHeight * 0.15, 1),
      reason: 'Comment ${ancestor.id} should rest at the jump alignment',
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('an ancestor jump after scrolling up by hand does not land '
      'above the ancestor', (WidgetTester tester) async {
    // Tall comments above the ancestor take the place of the short rows that
    // the list had measured next to its previous centre.
    seedThread((int id) => id <= 35 ? _tall : _short);
    await pumpThread(tester);

    // Arrive deep in the thread with a jump, then read back up.
    unawaited(cubit.scrollTo(index: 70, alignment: 0.15));
    await settle(tester);
    await dragBy(tester, 2400);

    await jumpToAncestor(tester, generations: 2);
  });

  testWidgets('an ancestor jump after scrolling down by hand does not land '
      'below the ancestor', (WidgetTester tester) async {
    seedThread((int id) => id <= 40 ? _short : _tall);
    await pumpThread(tester);

    // Read down from the top of the thread.
    await dragBy(tester, -3000);

    await jumpToAncestor(tester, generations: 2);
  });
}
