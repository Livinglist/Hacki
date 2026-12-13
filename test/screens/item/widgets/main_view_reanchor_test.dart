import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../mocks/mocks.dart';

class _MockFilterCubit extends MockCubit<FilterState> implements FilterCubit {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockOfflineRepository extends Mock implements OfflineRepository {}

class _MockHackerNewsWebRepository extends Mock
    implements HackerNewsWebRepository {}

class _MockCollapseStateCacheRepository extends Mock
    implements CollapseStateCacheRepository {}

class _MockAppLifecycleService extends Mock implements AppLifecycleService {}

const int _storyId = 100000;
const int _commentCount = 80;
const double _viewportHeight = 600;
const String _paragraph =
    'A long reply that wraps over several lines of the thread. ';

/// Regression tests for a jump that lands correctly and is then moved when
/// the list is centered on its topmost visible row.
///
/// Moving the center of an existing list keeps the rows it has laid out, at
/// offsets measured from the previous center. After the reader has scrolled
/// by hand for more than the cache extent, those offsets no longer lead back
/// to the new center, and the list used to show comments far above or below
/// the jump target. The list is now rebuilt from the new center instead.
void main() {
  late CommentsCubit cubit;
  late _MockPreferenceCubit preferences;
  late _MockBlocklistCubit blocklist;
  late _MockAuthBloc auth;
  late _MockStoriesBloc stories;
  late StreamController<AppLifecycleState> lifecycle;
  late TextEditingController editing;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    editing = TextEditingController();
    final _MockFilterCubit filterCubit = _MockFilterCubit();
    when(() => filterCubit.state).thenReturn(FilterState.init());
    preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    blocklist = _MockBlocklistCubit();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(const AuthState.init());
    stories = _MockStoriesBloc();
    when(() => stories.state).thenReturn(const StoriesState.init());
    final _MockAppLifecycleService appLifecycle = _MockAppLifecycleService();
    when(() => appLifecycle.stream).thenAnswer((_) => lifecycle.stream);
    final _MockCollapseStateCacheRepository collapseStates =
        _MockCollapseStateCacheRepository();
    when(
      () => collapseStates.saveStoryStates(any(), any()),
    ).thenAnswer((_) async {});

    cubit = CommentsCubit(
      filterCubit: filterCubit,
      preferenceCubit: preferences,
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
    await lifecycle.close();
    editing.dispose();
    await locator.reset();
  });

  /// One long reply chain, so every comment's ancestors are the comments
  /// above it, as listed by the Time Machine.
  void seedThread({required bool Function(int id) isLong}) {
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[
          for (int id = 1; id <= _commentCount; id++)
            () {
              final String text = isLong(id)
                  ? 'Comment $id. ${_paragraph * 12}'
                  : 'Comment $id.';
              cubit.globalKeys[id] = GlobalKey(debugLabel: 'comment $id');
              return BuildableComment.fromComment(
                Comment.fromJson(<String, dynamic>{
                  'id': id,
                  'parent': id == 1 ? _storyId : id - 1,
                  'by': 'someone',
                  'text': text,
                  'time': 1700000000,
                }).copyWith(level: 0),
                elements: LinkifierUtils.linkify(text),
              );
            }(),
        ],
        status: CommentsStatus.allLoaded,
      ),
    );
  }

  Future<void> pumpThread(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, _viewportHeight));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<CommentsCubit>.value(value: cubit),
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<StoriesBloc>.value(value: stories),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MainView(
              scrollOffsetListener: ScrollOffsetListener.create(),
              commentEditingController: editing,
              preferenceState: preferences.state,
              splitViewEnabled: false,
              onMoreTapped: (_, __) {},
              onShareTapped: (_, __) async {},
              onStoryUrlTapped: () {},
              shouldMarkNewComment: false,
              indentPadding: 8,
              indentLineWidth: 2,
              topPadding: 0,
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
  /// item it is centered on.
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

  ItemPosition? positionOf(Comment comment) {
    // Index zero is the thread header.
    final int index = cubit.state.comments.indexOf(comment) + 1;
    return cubit.itemPositionsListener.itemPositions.value
        .where((ItemPosition position) => position.index == index)
        .firstOrNull;
  }

  Comment firstVisibleComment() {
    for (final Comment comment in cubit.state.comments) {
      final ItemPosition? position = positionOf(comment);
      if (position != null && position.itemLeadingEdge >= 0) return comment;
    }
    fail('No comment starts inside the viewport');
  }

  Future<void> jumpToAncestor(
    WidgetTester tester, {
    required int generations,
  }) async {
    final Comment origin = firstVisibleComment();
    final Comment ancestor = cubit.state.comments.singleWhere(
      (Comment comment) => comment.id == origin.id - generations,
    );

    // What tapping a row of the Time Machine sheet does.
    final Future<void> jump = cubit.scrollToComment(ancestor, origin: origin);
    await settle(tester);
    await jump;
    await settle(tester);

    final ItemPosition? landed = positionOf(ancestor);
    expect(
      landed,
      isNotNull,
      reason:
          'Comment ${ancestor.id} should be on screen, but the list shows '
          'comment ${firstVisibleComment().id}',
    );
    expect(
      landed!.itemLeadingEdge,
      closeTo(0.15, 0.01),
      reason: 'Comment ${ancestor.id} should rest at the jump alignment',
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('an ancestor jump after scrolling up by hand does not land '
      'above the ancestor', (WidgetTester tester) async {
    // Long comments above the ancestor take the place of the short rows that
    // the list had measured next to its previous center.
    seedThread(isLong: (int id) => id <= 25);
    await pumpThread(tester);

    // Arrive deep in the thread with a jump, then read back up.
    unawaited(cubit.scrollTo(index: 70, alignment: 0.15));
    await settle(tester);
    await dragBy(tester, 2700);

    await jumpToAncestor(tester, generations: 2);
  });

  testWidgets('an ancestor jump after scrolling down by hand does not land '
      'below the ancestor', (WidgetTester tester) async {
    seedThread(isLong: (int id) => id > 40);
    await pumpThread(tester);

    // Read down from the top of the thread.
    await dragBy(tester, -3000);

    await jumpToAncestor(tester, generations: 2);
  });

  testWidgets('rebuilding the list after a jump keeps the header and comment '
      'state', (WidgetTester tester) async {
    seedThread(isLong: (int id) => false);
    await pumpThread(tester);
    final Finder title = find.textContaining('A thread', findRichText: true);
    final Finder comment = find.byKey(cubit.globalKeys[1]!);
    final Element titleBefore = tester.element(title);
    final Element commentBefore = tester.element(comment);

    // The header stays on screen above the first comment.
    unawaited(cubit.scrollTo(index: 1, alignment: 0.3));
    await settle(tester);

    expect(cubit.state.listAnchor.revision, 1);
    expect(tester.element(title), same(titleBefore));
    expect(tester.element(comment), same(commentBefore));
    expect(tester.takeException(), isNull);
  });
}
