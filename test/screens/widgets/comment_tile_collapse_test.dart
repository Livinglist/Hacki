import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/widgets/comment_tile.dart';
import 'package:hacki/screens/widgets/item_text.dart';
import 'package:hacki/services/services.dart';
import 'package:linkify/linkify.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../mocks/mocks.dart';

class _MockFilterCubit extends MockCubit<FilterState> implements FilterCubit {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockOfflineRepository extends Mock implements OfflineRepository {}

class _MockHackerNewsWebRepository extends Mock
    implements HackerNewsWebRepository {}

class _MockCollapseStateCacheRepository extends Mock
    implements CollapseStateCacheRepository {}

class _MockAppLifecycleService extends Mock implements AppLifecycleService {}

const int _storyId = 100;

Comment _comment(int id, {int? parent}) => Comment.fromJson(<String, dynamic>{
  'id': id,
  'parent': parent ?? _storyId,
  'by': 'someone',
  'text': List<String>.filled(8, 'A comment that can be collapsed.').join('\n'),
}).copyWith(level: parent == null ? 0 : 1);

void main() {
  late CommentsCubit cubit;
  late _MockPreferenceCubit preferenceCubit;
  late _MockBlocklistCubit blocklistCubit;
  late _MockAuthBloc authBloc;
  late StreamController<AppLifecycleState> lifecycle;
  late GlobalKey targetKey;
  late GlobalKey appBarKey;
  late int targetId;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    targetKey = GlobalKey();
    appBarKey = GlobalKey();
    targetId = 3;
    final _MockFilterCubit filterCubit = _MockFilterCubit();
    when(() => filterCubit.state).thenReturn(FilterState.init());
    preferenceCubit = _MockPreferenceCubit();
    when(() => preferenceCubit.state).thenReturn(PreferenceState.init());
    blocklistCubit = _MockBlocklistCubit();
    when(() => blocklistCubit.state).thenReturn(BlocklistState.init());
    authBloc = _MockAuthBloc();
    when(() => authBloc.state).thenReturn(const AuthState.init());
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
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[
          _comment(1),
          _comment(2),
          _comment(3),
          _comment(4, parent: 3),
          _comment(5),
        ],
        status: CommentsStatus.allLoaded,
      ),
    );
  });

  tearDown(() async {
    await cubit.close();
    await lifecycle.close();
    await locator.reset();
  });

  Future<void> pumpThread(
    WidgetTester tester, {
    Size size = const Size(390, 1000),
    double statusBarInset = 0,
    double targetTop = 64,
    double? viewportTopInset,
    bool overlayAppBar = false,
    bool realTiles = false,
    bool paddedTiles = false,
    bool selectable = false,
    double viewportOffset = 0,
    bool longHeader = false,
    bool manualScrollFromHeader = false,
  }) async {
    final GlobalKey viewportKey = GlobalKey();
    final String headerText = List<String>.filled(
      100,
      'A long story paragraph with enough text to wrap over several lines.',
    ).join('\n\n');
    final BuildableStory headerStory = BuildableStory.fromStory(
      Story.fromJson(<String, dynamic>{
        'id': _storyId,
        'by': 'author',
        'title': 'A long story',
        'text': headerText,
      }),
      elements: <LinkifyElement>[TextElement(headerText)],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: statusBarInset);
    await tester.binding.setSurfaceSize(size);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<CommentsCubit>.value(value: cubit),
          BlocProvider<PreferenceCubit>.value(value: preferenceCubit),
          BlocProvider<BlocklistCubit>.value(value: blocklistCubit),
          BlocProvider<AuthBloc>.value(value: authBloc),
        ],
        child: MaterialApp(
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: overlayAppBar
                ? null
                : AppBar(key: appBarKey, title: const Text('Thread')),
            body: Stack(
              children: <Widget>[
                Positioned.fill(
                  top: viewportOffset,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: cubit.onThreadScrollNotification,
                    child: BlocBuilder<CommentsCubit, CommentsState>(
                      builder: (BuildContext context, CommentsState state) =>
                          ScrollablePositionedList.builder(
                            key: viewportKey,
                            itemScrollController: cubit.itemScrollController,
                            itemPositionsListener: cubit.itemPositionsListener,
                            minCacheExtent: 2000,
                            itemCount: state.comments.length + 2,
                            itemBuilder: (BuildContext context, int index) {
                              if (index == 0) {
                                if (longHeader) {
                                  return Padding(
                                    padding: EdgeInsets.only(
                                      top: statusBarInset + kToolbarHeight,
                                      left: 8,
                                      bottom: 8,
                                    ),
                                    child: ItemText(
                                      item: headerStory,
                                      textScaler: TextScaler.noScaling,
                                      selectable: true,
                                    ),
                                  );
                                }
                                return const SizedBox(height: 100);
                              }
                              if (index > state.comments.length) {
                                return SizedBox(height: size.height);
                              }
                              final Comment comment = state.comments[index - 1];
                              if (comment.isHiddenByUser) {
                                return const SizedBox.shrink();
                              }
                              if (comment.id != targetId && !realTiles) {
                                return const SizedBox(height: 240);
                              }
                              final GlobalKey rowKey = comment.id == targetId
                                  ? targetKey
                                  : cubit.globalKeys.putIfAbsent(
                                      comment.id,
                                      GlobalKey.new,
                                    );
                              final Widget tile = CommentTile(
                                key: paddedTiles ? null : rowKey,
                                comment: comment,
                                fetchMode: FetchMode.eager,
                                level: comment.level,
                                isSelectable: selectable,
                                viewportTopInset: viewportTopInset,
                              );
                              return paddedTiles
                                  ? Padding(
                                      key: rowKey,
                                      padding: EdgeInsets.only(
                                        left: comment.level * 12 + 4,
                                      ),
                                      child: tile,
                                    )
                                  : tile;
                            },
                          ),
                    ),
                  ),
                ),
                if (overlayAppBar)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SizedBox(
                      key: appBarKey,
                      height: viewportTopInset,
                      child: const Material(child: Text('Thread')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Rect viewportRect = tester.getRect(find.byKey(viewportKey));
    if (manualScrollFromHeader) {
      for (int attempt = 0; attempt < 30; attempt++) {
        final RenderObject? targetBox = targetKey.currentContext
            ?.findRenderObject();
        final double delta = targetBox is RenderBox && targetBox.hasSize
            ? targetTop - targetBox.localToGlobal(Offset.zero).dy
            : -500;
        if (delta.abs() < 1) break;
        final double drag = delta.clamp(-500, 500);
        await tester.dragFrom(
          Offset(size.width - 40, size.height * 0.7),
          Offset(0, drag + drag.sign * 20),
        );
        await tester.pumpAndSettle();
      }
    } else {
      cubit.itemScrollController.jumpTo(
        index:
            cubit.state.comments.indexWhere((Comment c) => c.id == targetId) +
            1,
        alignment: (targetTop - viewportRect.top) / viewportRect.height,
      );
    }
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(targetTop, 1));
  }

  Future<void> toggleTarget(
    WidgetTester tester, {
    bool expectedCollapsed = true,
  }) async {
    final Finder tile = find.byKey(targetKey);
    final InkWell header = tester.widget<InkWell>(
      find.descendant(of: tile, matching: find.byType(InkWell)).first,
    );
    header.onTap!();
    await tester.pump();
    expect(
      cubit.state.comments
          .singleWhere((Comment c) => c.id == targetId)
          .isCollapsedByUser,
      expectedCollapsed,
    );
  }

  Future<void> settleCollapse(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
  }

  for (final ({double height, double inset, double top}) viewport
      in <({double height, double inset, double top})>[
        (height: 1000, inset: 0, top: 64),
        (height: 844, inset: 24, top: 84),
      ]) {
    testWidgets('collapse preserves a visible tile at ${viewport.height}px '
        'with ${viewport.inset}px status bar', (WidgetTester tester) async {
      await pumpThread(
        tester,
        size: Size(390, viewport.height),
        statusBarInset: viewport.inset,
        targetTop: viewport.top,
      );
      expect(
        tester.getTopLeft(find.byKey(targetKey)).dy,
        greaterThan(tester.getBottomLeft(find.byKey(appBarKey)).dy),
      );
      await toggleTarget(tester);
      await settleCollapse(tester);
      expect(
        tester.getTopLeft(find.byKey(targetKey)).dy,
        closeTo(viewport.top, 1),
      );
    });
  }

  for (final double height in <double>[600, 844]) {
    testWidgets('collapse reveals a tile behind the app bar at ${height}px', (
      WidgetTester tester,
    ) async {
      await pumpThread(
        tester,
        size: Size(390, height),
        statusBarInset: 44,
        targetTop: 88,
      );
      final double appBarBottom = tester
          .getBottomLeft(find.byKey(appBarKey))
          .dy;
      expect(
        tester.getTopLeft(find.byKey(targetKey)).dy,
        lessThan(appBarBottom),
      );
      await toggleTarget(tester);
      await settleCollapse(tester);
      expect(
        tester.getTopLeft(find.byKey(targetKey)).dy,
        greaterThanOrEqualTo(appBarBottom),
      );
    });
  }

  testWidgets('collapse preserves a manually scrolled reverse-sliver tile', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester, targetTop: 200);
    final double targetHeight = tester.getSize(find.byKey(targetKey)).height;
    // Pin a later row as the layout center, then scroll back to the target.
    // Changing a reverse-sliver row's height otherwise moves its leading edge.
    cubit.itemScrollController.jumpTo(
      index: 5,
      alignment: (200 + targetHeight + 240) / 1000,
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -30),
    );
    await tester.pumpAndSettle();
    final double before = tester.getTopLeft(find.byKey(targetKey)).dy;
    expect(before, greaterThan(kToolbarHeight));

    await toggleTarget(tester);
    await settleCollapse(tester);
    expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(before, 1));
  });

  testWidgets('a newer programmatic jump cancels a pending collapse reveal', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester, targetTop: 48);
    await toggleTarget(tester);
    final Future<void> jump = cubit.scrollToComment(
      cubit.state.comments.last,
      alignment: 0.4,
    );
    await settleCollapse(tester);
    await jump;
    final ItemPosition position = cubit
        .itemPositionsListener
        .itemPositions
        .value
        .singleWhere((ItemPosition p) => p.index == 5);
    expect(position.itemLeadingEdge, closeTo(0.4, 0.01));
  });

  testWidgets('manual scrolling cancels a pending collapse reveal', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester, targetTop: 48);
    await toggleTarget(tester);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -80),
    );
    await tester.pump();
    final double afterDrag = tester.getTopLeft(find.byKey(targetKey)).dy;
    await settleCollapse(tester);
    expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(afterDrag, 1));
  });

  testWidgets('expanding a visible tile preserves its position', (
    WidgetTester tester,
  ) async {
    cubit.emit(
      cubit.state.copyWith(
        comments: cubit.state.comments.map((Comment comment) {
          if (comment.id == 3) {
            return comment.copyWith(isCollapsedByUser: true);
          }
          if (comment.id == 4) return comment.copyWith(isHiddenByUser: true);
          return comment;
        }).toList(),
      ),
    );
    await pumpThread(tester);
    await toggleTarget(tester, expectedCollapsed: false);
    await settleCollapse(tester);
    expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(64, 1));
  });

  testWidgets('collapse reveals a tile whose top is above the viewport', (
    WidgetTester tester,
  ) async {
    await pumpThread(
      tester,
      size: const Size(390, 600),
      statusBarInset: 44,
      targetTop: -40,
    );
    await toggleTarget(tester);
    await settleCollapse(tester);
    expect(
      tester.getTopLeft(find.byKey(targetKey)).dy,
      greaterThanOrEqualTo(100),
    );
  });

  testWidgets('collapse uses the explicit inset for an overlaid app bar', (
    WidgetTester tester,
  ) async {
    await pumpThread(
      tester,
      size: const Size(390, 600),
      targetTop: 88,
      viewportTopInset: 120,
      overlayAppBar: true,
    );
    await toggleTarget(tester);
    await settleCollapse(tester);
    expect(
      tester.getTopLeft(find.byKey(targetKey)).dy,
      greaterThanOrEqualTo(120),
    );
  });

  testWidgets('a removed comment cannot trigger a delayed collapse reveal', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester, targetTop: 48);
    await toggleTarget(tester);
    cubit.emit(
      cubit.state.copyWith(
        comments: cubit.state.comments
            .where((Comment comment) => comment.id != 3 && comment.id != 4)
            .toList(),
      ),
    );
    await tester.pump();
    final Future<void> jump = cubit.scrollTo(index: 3, alignment: 0.3);
    await settleCollapse(tester);
    await jump;
    final ItemPosition position = cubit
        .itemPositionsListener
        .itemPositions
        .value
        .singleWhere((ItemPosition p) => p.index == 3);
    expect(position.itemLeadingEdge, closeTo(0.3, 0.01));
    expect(tester.takeException(), isNull);
  });

  for (final double top in <double>[84, 120, 220]) {
    testWidgets('nested real tiles preserve a visible header at $top '
        'throughout collapse', (WidgetTester tester) async {
      cubit.emit(
        cubit.state.copyWith(
          comments: <Comment>[
            _comment(1),
            _comment(2, parent: 1),
            _comment(3, parent: 2).copyWith(level: 2),
            _comment(4, parent: 3).copyWith(level: 3),
            _comment(5),
          ],
        ),
      );
      await pumpThread(
        tester,
        size: const Size(390, 844),
        statusBarInset: 24,
        viewportTopInset: 80,
        targetTop: top,
        realTiles: true,
        paddedTiles: true,
        selectable: true,
      );
      await toggleTarget(tester);
      for (int frame = 0; frame < 24; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getTopLeft(find.byKey(targetKey)).dy,
          closeTo(top, 1),
          reason: 'The tile moved during frame $frame',
        );
      }
      await settleCollapse(tester);
      expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(top, 1));
    });
  }

  testWidgets('an offset viewport preserves a header below the app bar', (
    WidgetTester tester,
  ) async {
    await pumpThread(
      tester,
      size: const Size(390, 844),
      statusBarInset: 24,
      targetTop: 100,
      viewportOffset: 64,
      realTiles: true,
      paddedTiles: true,
      selectable: true,
    );
    expect(tester.getBottomLeft(find.byKey(appBarKey)).dy, 80);
    await toggleTarget(tester);
    await settleCollapse(tester);
    expect(tester.getTopLeft(find.byKey(targetKey)).dy, closeTo(100, 1));
  });

  for (final double top in <double>[68, 84, 180]) {
    testWidgets('first comment after a long story stays near its position '
        'at $top', (WidgetTester tester) async {
      targetId = 1;
      await pumpThread(
        tester,
        statusBarInset: 24,
        viewportTopInset: 80,
        targetTop: top,
        realTiles: true,
        paddedTiles: true,
        selectable: true,
        longHeader: true,
        manualScrollFromHeader: true,
      );
      await toggleTarget(tester);
      await settleCollapse(tester);
      expect(
        tester.getTopLeft(find.byKey(targetKey)).dy,
        closeTo(top < 80 ? 80 : top, 1),
      );
    });
  }
}
