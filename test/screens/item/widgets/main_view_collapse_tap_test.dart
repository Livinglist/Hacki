import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:collection/collection.dart';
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

/// Regression tests for the thread scrolling by itself when the text of a
/// comment is tapped to collapse it.
///
/// The tap focuses the comment's selectable text, which asks to have its
/// caret shown on screen. Once a jump has centered the list on a row that
/// does not start at the top of the viewport, the viewport misjudges where
/// the caret is by that offset and scrolls to "reveal" a caret that was
/// already visible. A story with a long text makes the offset larger than
/// the screen, which throws the tapped comment off screen.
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
      () => collapseStates.cachedItemIdToPreviousStates,
    ).thenReturn(<int, Map<int, Comment>>{});
    when(
      () => collapseStates.saveStoryStates(any(), any()),
    ).thenAnswer((_) async {});
    final MockHackerNewsRepository repository = MockHackerNewsRepository();
    when(
      () => repository.fetchAllCommentsRecursivelyStream(
        ids: any(named: 'ids'),
        level: any(named: 'level'),
      ),
    ).thenAnswer((_) => const Stream<Comment>.empty());

    cubit = CommentsCubit(
      filterCubit: filterCubit,
      preferenceCubit: preferences,
      isOfflineReading: false,
      item: Story.fromJson(<String, dynamic>{
        'id': _storyId,
        'title': 'A thread',
        'by': 'author',
        // Taller than the viewport.
        'text': List<String>.filled(12, _paragraph * 3).join('<p>'),
      }),
      defaultFetchMode: FetchMode.eager,
      defaultCommentsOrder: CommentsOrder.natural,
      commentCache: CommentCache(),
      offlineRepository: _MockOfflineRepository(),
      hackerNewsRepository: repository,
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

  void seedThread({int? parentId}) {
    final List<Comment> comments = <Comment>[
      for (int id = 1; id <= _commentCount; id++)
        () {
          final bool isReply = parentId != null && id == parentId + 1;
          final String text = 'Comment $id. ${_paragraph * (1 + id % 4)}';
          cubit.globalKeys[id] = GlobalKey(debugLabel: 'comment $id');
          return BuildableComment.fromComment(
            Comment.fromJson(<String, dynamic>{
              'id': id,
              'parent': isReply ? parentId : _storyId,
              'by': 'someone',
              'text': text,
              'time': 1700000000,
            }).copyWith(level: isReply ? 1 : 0),
            elements: LinkifierUtils.linkify(text),
          );
        }(),
    ];
    cubit.emit(
      cubit.state.copyWith(
        comments: comments,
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

  double topOf(WidgetTester tester, Comment comment) =>
      tester.getTopLeft(find.byKey(cubit.globalKeys[comment.id]!)).dy;

  /// A comment that starts in the lower half of the screen, where the
  /// misjudged caret used to count as below the viewport.
  Comment commentInLowerHalf() {
    for (final ItemPosition position
        in cubit.itemPositionsListener.itemPositions.value.sorted(
          (ItemPosition a, ItemPosition b) => a.index.compareTo(b.index),
        )) {
      final bool isComment =
          position.index > 0 && position.index <= cubit.state.comments.length;
      if (isComment &&
          position.itemLeadingEdge >= 0.5 &&
          position.itemLeadingEdge < 0.85) {
        return cubit.state.comments[position.index - 1];
      }
    }
    fail('No comment starts in the lower half of the viewport');
  }

  Future<void> expectTextTapKeepsCommentInPlace(WidgetTester tester) async {
    final Comment comment = commentInLowerHalf();
    final double top = topOf(tester, comment);

    // Below the header row of the tile, on the comment's text.
    await tester.tapAt(
      tester.getTopLeft(find.byKey(cubit.globalKeys[comment.id]!)) +
          const Offset(60, 34),
    );
    await settle(tester);

    expect(
      cubit.state.comments
          .singleWhere((Comment e) => e.id == comment.id)
          .isCollapsedByUser,
      isTrue,
      reason: 'The tap should have collapsed comment ${comment.id}',
    );
    expect(
      find.byKey(cubit.globalKeys[comment.id]!),
      findsOneWidget,
      reason: 'Comment ${comment.id} should still be on screen',
    );
    expect(
      topOf(tester, comment),
      top,
      reason: 'Comment ${comment.id} should stay where it was tapped',
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('tapping the text of a comment after a jump from a story with a '
      'long text keeps the comment in place', (WidgetTester tester) async {
    seedThread();
    await pumpThread(tester);

    // The story is still the topmost row, far above the viewport, when the
    // list is centered again after this jump.
    cubit.scrollToNextRoot();
    await settle(tester);

    await expectTextTapKeepsCommentInPlace(tester);
  });

  testWidgets('tapping the text of a comment after a jump deep in the thread '
      'keeps the comment in place', (WidgetTester tester) async {
    seedThread();
    await pumpThread(tester);

    unawaited(cubit.scrollTo(index: 40, alignment: 0.15));
    await settle(tester);

    await expectTextTapKeepsCommentInPlace(tester);
  });

  testWidgets('a branch above the last jump stays put when toggled', (
    WidgetTester tester,
  ) async {
    const int parentId = 41;
    seedThread(parentId: parentId);
    await pumpThread(tester);

    // The parent and its reply are above the row the list is centered on.
    cubit.itemScrollController.jumpTo(index: parentId + 2, alignment: 0.85);
    await settle(tester);
    final Comment parent = cubit.state.comments[parentId - 1];
    final double top = topOf(tester, parent);
    expect(top, inExclusiveRange(60, 480));

    for (final bool collapsed in <bool>[true, false]) {
      await tester.tapAt(Offset(60, top + 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(topOf(tester, parent), closeTo(top, 1));
      await settle(tester);
      expect(cubit.state.comments[parentId - 1].isCollapsedByUser, collapsed);
      expect(cubit.state.comments[parentId].isHiddenByUser, collapsed);
      expect(topOf(tester, parent), closeTo(top, 1));
    }
  });

  testWidgets('collapsing after scrolling back past the cache keeps the row', (
    WidgetTester tester,
  ) async {
    seedThread();
    await pumpThread(tester);
    unawaited(cubit.scrollTo(index: 70, alignment: 0.15));
    await settle(tester);
    for (int i = 0; i < 10; i++) {
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, 300),
      );
      await tester.pump();
    }
    await settle(tester);
    await expectTextTapKeepsCommentInPlace(tester);
  });

  testWidgets('corrects again if a row returns during the first scroll', (
    WidgetTester tester,
  ) async {
    seedThread();
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 39, alignment: 0.15);
    await settle(tester);
    final Comment target = cubit.state.comments[40];
    final double top = topOf(tester, target);
    await tester.tapAt(Offset(60, top + 10));
    await tester.pump();
    final CommentsState collapsed = cubit.state;
    expect(collapsed.comments[40].isCollapsedByUser, isTrue);

    // A refresh removes the preceding row and moves the target up one index.
    cubit.emit(
      collapsed.copyWith(
        comments: List<Comment>.of(collapsed.comments)..removeAt(39),
      ),
    );
    await tester.pump();
    final double shifted = topOf(tester, target);
    expect(shifted, lessThan(top));

    // Restore the preceding row partway through the correction. The target
    // now overshoots, so the list needs to scroll in the opposite direction.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(topOf(tester, target), inExclusiveRange(shifted, top));
    cubit.emit(collapsed);
    await tester.pump();
    expect(topOf(tester, target), greaterThan(top));
    await settle(tester);
    expect(topOf(tester, target), closeTo(top, 1));
    expect(cubit.state.comments[40].isCollapsedByUser, isTrue);
  });

  testWidgets('brings a linked comment near the top back into view', (
    WidgetTester tester,
  ) async {
    final Comment target = BuildableComment.fromComment(
      Comment.fromJson(const <String, dynamic>{
        'id': 41,
        'parent': _storyId,
        'by': 'someone',
        'text': _paragraph,
        'time': 1700000000,
      }),
      elements: LinkifierUtils.linkify(_paragraph),
    );
    await cubit.init(
      shouldOnlyShowTargetComment: true,
      targetAncestors: <Comment>[target],
    );
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 1, alignment: 0.05);
    await settle(tester);
    await tester.tapAt(Offset(60, topOf(tester, target) + 10));
    await settle(tester);
    expect(topOf(tester, target), closeTo(_viewportHeight * 0.15, 1));
    expect(cubit.state.comments.single.isCollapsedByUser, isTrue);
  });

  testWidgets('a drag during collapse cancels the pending correction', (
    WidgetTester tester,
  ) async {
    seedThread();
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 41, alignment: 0.05);
    await settle(tester);
    final Comment target = cubit.state.comments[40];
    await tester.tapAt(Offset(60, topOf(tester, target) + 10));
    await tester.pump();
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, 180),
    );
    await settle(tester);
    expect(topOf(tester, target), greaterThan(_viewportHeight * 0.25));
  });

  testWidgets('a new jump during collapse wins over the pending correction', (
    WidgetTester tester,
  ) async {
    seedThread();
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 41, alignment: 0.05);
    await settle(tester);
    await tester.tapAt(
      Offset(60, topOf(tester, cubit.state.comments[40]) + 10),
    );
    await tester.pump();
    unawaited(cubit.scrollTo(index: 40, alignment: 0.15));
    await settle(tester);
    expect(
      topOf(tester, cubit.state.comments[39]),
      closeTo(_viewportHeight * 0.15, 1),
    );
  });
}
