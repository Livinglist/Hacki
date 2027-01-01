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
      () => collapseStates.saveStoryStates(any(), any()),
    ).thenAnswer((_) async {});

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

  void seedThread() {
    final List<Comment> comments = <Comment>[
      for (int id = 1; id <= _commentCount; id++)
        () {
          final String text = 'Comment $id. ${_paragraph * (1 + id % 4)}';
          cubit.globalKeys[id] = GlobalKey(debugLabel: 'comment $id');
          return BuildableComment.fromComment(
            Comment.fromJson(<String, dynamic>{
              'id': id,
              'parent': _storyId,
              'by': 'someone',
              'text': text,
              'time': 1700000000,
            }).copyWith(level: 0),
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
}
