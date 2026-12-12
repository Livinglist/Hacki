import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/shine_overlay.dart';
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

class _MockThreadNavigationButtonCubit
    extends MockCubit<ThreadNavigationButtonState>
    implements ThreadNavigationButtonCubit {}

const int _storyId = 100;

Comment _comment(int id, {int? parent}) => Comment.fromJson(<String, dynamic>{
  'id': id,
  'parent': parent ?? _storyId,
  'by': 'someone',
  'text': 'Comment $id',
}).copyWith(level: parent == null ? 0 : 1);

void main() {
  late CommentsCubit cubit;
  late _MockPreferenceCubit preferenceCubit;
  late _MockThreadNavigationButtonCubit buttonCubit;
  late StreamController<AppLifecycleState> lifecycle;
  late StreamController<PreferenceState> preferenceChanges;
  late PreferenceState preferenceState;
  late CommentsCubit Function() createCubit;
  late Map<int, double> commentHeights;

  void seedComments() {
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[
          _comment(1),
          _comment(2, parent: 1),
          _comment(3),
          _comment(4, parent: 3),
          _comment(5),
          _comment(6, parent: 5),
          _comment(7),
        ],
        status: CommentsStatus.allLoaded,
      ),
    );
  }

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    preferenceChanges = StreamController<PreferenceState>.broadcast();
    preferenceState = PreferenceState.init();
    commentHeights = <int, double>{};
    final _MockFilterCubit filterCubit = _MockFilterCubit();
    when(() => filterCubit.state).thenReturn(FilterState.init());
    preferenceCubit = _MockPreferenceCubit();
    when(() => preferenceCubit.state).thenAnswer((_) => preferenceState);
    when(
      () => preferenceCubit.stream,
    ).thenAnswer((_) => preferenceChanges.stream);
    buttonCubit = _MockThreadNavigationButtonCubit();
    when(
      () => buttonCubit.state,
    ).thenReturn(ThreadNavigationButtonState.init());
    final _MockAppLifecycleService appLifecycle = _MockAppLifecycleService();
    when(() => appLifecycle.stream).thenAnswer((_) => lifecycle.stream);
    final _MockCollapseStateCacheRepository collapseStates =
        _MockCollapseStateCacheRepository();
    when(
      () => collapseStates.saveStoryStates(any(), any()),
    ).thenAnswer((_) async {});

    createCubit = () => CommentsCubit(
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
    cubit = createCubit();
    seedComments();
  });

  tearDown(() async {
    await cubit.close();
    await preferenceChanges.close();
    await lifecycle.close();
    await locator.reset();
  });

  void changePreference(Preference<dynamic> preference) {
    preferenceState = preferenceState.copyWithPreference(preference);
    preferenceChanges.add(preferenceState);
  }

  Future<void> startWithPreferences(
    WidgetTester tester,
    PreferenceState initial,
  ) => tester.runAsync(() async {
    await cubit.close();
    preferenceState = initial;
    cubit = createCubit();
    seedComments();
  });

  Future<void> pumpThread(
    WidgetTester tester, {
    bool animateRoots = false,
    GlobalKey? captureKey,
    ThemeData? theme,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final Widget app = MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<CommentsCubit>.value(value: cubit),
        BlocProvider<PreferenceCubit>.value(value: preferenceCubit),
        BlocProvider<ThreadNavigationButtonCubit>.value(value: buttonCubit),
      ],
      child: FeatureDiscovery(
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Stack(
              children: <Widget>[
                NotificationListener<ScrollNotification>(
                  onNotification: cubit.onThreadScrollNotification,
                  child: BlocBuilder<CommentsCubit, CommentsState>(
                    buildWhen:
                        (CommentsState previous, CommentsState current) =>
                            previous.comments != current.comments,
                    builder: (BuildContext context, CommentsState state) {
                      return ScrollablePositionedList.builder(
                        itemScrollController: cubit.itemScrollController,
                        itemPositionsListener: cubit.itemPositionsListener,
                        itemCount: state.comments.length + 2,
                        itemBuilder: (BuildContext context, int index) {
                          if (index == 0) return const SizedBox(height: 100);
                          if (index > state.comments.length) {
                            return const SizedBox(height: 600);
                          }
                          final Comment comment = state.comments[index - 1];
                          final GlobalKey? key = cubit.globalKeys[comment.id];
                          if (comment.isHiddenByUser) {
                            return SizedBox.shrink(key: key);
                          }
                          if (animateRoots && comment.isRoot) {
                            return AnimatedCrossFade(
                              key: key,
                              duration: AppDurations.commentExpansion,
                              crossFadeState: comment.isCollapsedByUser
                                  ? CrossFadeState.showFirst
                                  : CrossFadeState.showSecond,
                              firstChild: const SizedBox(height: 40),
                              secondChild: SizedBox(
                                height: commentHeights[comment.id] ?? 240,
                              ),
                            );
                          }
                          return SizedBox(
                            key: key,
                            height: comment.isCollapsedByUser
                                ? 40
                                : commentHeights[comment.id] ??
                                      (comment.isRoot ? 240 : 40),
                            child: Text(comment.text),
                          );
                        },
                      );
                    },
                  ),
                ),
                const FloatingSkipButtons(),
                const FloatingHistoryButtons(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      captureKey == null ? app : RepaintBoundary(key: captureKey, child: app),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settleScroll(WidgetTester tester) async {
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
  }

  Future<void> settleCommentJump(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }
  }

  Future<Uint8List> capturePixels(
    WidgetTester tester,
    GlobalKey captureKey,
  ) async {
    final RenderRepaintBoundary boundary =
        captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage();
      final ByteData bytes = (await image.toByteData())!;
      final Uint8List pixels = bytes.buffer.asUint8List();
      image.dispose();
      return pixels;
    }))!;
  }

  int changedPixels(
    Uint8List actual,
    Uint8List baseline,
    Rect region, {
    required int width,
    required int height,
  }) {
    final Rect clipped = region.intersect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    int changed = 0;
    for (int y = clipped.top.ceil(); y < clipped.bottom.floor(); y++) {
      for (int x = clipped.left.ceil(); x < clipped.right.floor(); x++) {
        final int offset = (y * width + x) * 4;
        int difference = 0;
        for (int channel = 0; channel < 3; channel++) {
          difference += (actual[offset + channel] - baseline[offset + channel])
              .abs();
        }
        if (difference > 12) changed++;
      }
    }
    return changed;
  }

  void expectPosition(int index, double alignment) {
    final List<ItemPosition> positions = cubit
        .itemPositionsListener
        .itemPositions
        .value
        .where((ItemPosition item) => item.index == index)
        .toList();
    expect(
      positions,
      hasLength(1),
      reason: 'List item $index should be visible',
    );
    expect(positions.single.itemLeadingEdge, closeTo(alignment, 0.01));
  }

  double alignmentOf(int index) => cubit
      .itemPositionsListener
      .itemPositions
      .value
      .singleWhere((ItemPosition position) => position.index == index)
      .itemLeadingEdge;

  for (final bool historyEnabled in <bool>[true, false]) {
    testWidgets('root skips follow their last target with history '
        '${historyEnabled ? 'on' : 'off'}', (WidgetTester tester) async {
      await startWithPreferences(
        tester,
        PreferenceState.init().copyWithPreference(
          HistoryButtonsPreference(val: historyEnabled),
        ),
      );
      commentHeights[3] = 40;
      await pumpThread(tester);

      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(3, 0.15);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(5, 0.15);
      // The short preceding root is still visible above the jump target.
      expect(alignmentOf(3), greaterThan(0));
      expect(alignmentOf(3), lessThan(0.1));

      cubit.scrollToPreviousRoot();
      await settleScroll(tester);
      expectPosition(3, 0.15);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(5, 0.15);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(7, 0.15);
    });

    testWidgets('manual scrolling resets the root skip target with history '
        '${historyEnabled ? 'on' : 'off'}', (WidgetTester tester) async {
      await startWithPreferences(
        tester,
        PreferenceState.init().copyWithPreference(
          HistoryButtonsPreference(val: historyEnabled),
        ),
      );
      commentHeights[3] = 40;
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(5, 0.15);

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, 500),
      );
      await settleScroll(tester);
      expectPosition(0, 0);

      cubit.scrollToNextRoot();
      await settleScroll(tester);
      expectPosition(3, 0.15);
    });
  }

  testWidgets('rapid root skips advance from each pending target', (
    WidgetTester tester,
  ) async {
    commentHeights[3] = 40;
    await pumpThread(tester);

    cubit
      ..scrollToNextRoot()
      ..scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);

    cubit
      ..scrollToPreviousRoot()
      ..scrollToPreviousRoot();
    await settleScroll(tester);
    expectPosition(1, 0.15);
  });

  testWidgets('next root skip does not repeat a target below short rows', (
    WidgetTester tester,
  ) async {
    commentHeights[3] = 10;
    commentHeights[4] = 10;
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(alignmentOf(3), greaterThan(0.1));

    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(7, 0.15);
  });

  testWidgets('root skips resolve the last target after comments move', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    final Map<int, Comment> comments = <int, Comment>{
      for (final Comment comment in cubit.state.comments) comment.id: comment,
    };
    cubit.emit(
      cubit.state.copyWith(
        comments: <int>[
          1,
          2,
          5,
          6,
          3,
          4,
          7,
        ].map((int id) => comments[id]!).toList(),
      ),
    );
    await settleScroll(tester);

    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expect(cubit.state.comments[4].id, 3);
    expectPosition(5, 0.15);
  });

  testWidgets('an unrelated jump resets the root skip target', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);

    unawaited(cubit.scrollTo(index: 0));
    await settleScroll(tester);
    expectPosition(0, 0);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(3, 0.15);
  });

  for (final bool skipButtonsEnabled in <bool>[true, false]) {
    testWidgets(
      'history off with skip buttons ${skipButtonsEnabled ? 'on' : 'off'} '
      'skips history while comment jumps keep working',
      (WidgetTester tester) async {
        await startWithPreferences(
          tester,
          PreferenceState.init()
              .copyWithPreference(const HistoryButtonsPreference(val: false))
              .copyWithPreference(
                SkipButtonsPreference(val: skipButtonsEnabled),
              ),
        );
        await pumpThread(tester);

        cubit.scrollToNextRoot();
        await settleScroll(tester);
        expectPosition(3, 0.15);
        cubit.scrollToNextRoot();
        await settleScroll(tester);
        expectPosition(5, 0.15);
        cubit.scrollToPreviousRoot();
        await settleScroll(tester);
        expectPosition(3, 0.15);

        final Future<void> searchJump = cubit.scrollToComment(
          cubit.state.comments.last,
        );
        await settleScroll(tester);
        await searchJump;
        expectPosition(7, 0.15);

        final Future<void> topJump = cubit.scrollTo(
          index: 0,
          recordNavigation: true,
        );
        await settleScroll(tester);
        await topJump;
        expectPosition(0, 0);
        expect(cubit.state.navigationStack, isEmpty);

        final List<CommentsState> emitted = <CommentsState>[];
        final StreamSubscription<CommentsState> subscription = cubit.stream
            .listen(emitted.add);
        addTearDown(subscription.cancel);
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -90),
        );
        await settleScroll(tester);
        final double scrolledAlignment = alignmentOf(0);
        cubit
          ..navigateBack()
          ..navigateForward();
        await settleScroll(tester);
        expectPosition(0, scrolledAlignment);
        expect(cubit.state.navigationStack, isEmpty);
        expect(cubit.state.hasScrolledFromNavigation, isFalse);
        expect(emitted, isEmpty);
      },
    );
  }

  testWidgets('history navigation works with skip buttons disabled', (
    WidgetTester tester,
  ) async {
    await startWithPreferences(
      tester,
      PreferenceState.init().copyWithPreference(
        const SkipButtonsPreference(val: false),
      ),
    );
    await pumpThread(tester);
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
    expect(find.byIcon(Icons.turn_left), findsOneWidget);
    expect(find.byIcon(Icons.turn_right), findsOneWidget);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[2]);
    await settleScroll(tester);
    await jump;
    expectPosition(3, 0.15);
    expect(cubit.state.navigationStack.last.targetComment?.id, 3);

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(0, 0);
    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(3, 0.15);

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(3, 0.15);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(0, 0);
  });

  testWidgets('toggling skip buttons preserves active history', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    final List<NavigationAnchor> saved = cubit.state.navigationStack;

    changePreference(const SkipButtonsPreference(val: false));
    await settleScroll(tester);
    expect(cubit.state.navigationStack, same(saved));
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
    expect(find.byIcon(Icons.turn_left), findsOneWidget);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(3, 0.15);

    changePreference(const SkipButtonsPreference(val: true));
    await settleScroll(tester);
    expect(cubit.state.navigationStack, same(saved));
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
    expect(find.byIcon(Icons.turn_right), findsOneWidget);
    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationStack, same(saved));
  });

  testWidgets('disabling history freezes saved stops and ignores navigation', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    final List<NavigationAnchor> saved = cubit.state.navigationStack;
    final int savedIndex = cubit.state.navigationIndex;

    changePreference(const HistoryButtonsPreference(val: false));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(3);
    cubit
      ..navigateBack()
      ..navigateForward();
    await settleScroll(tester);
    expectPosition(3, scrolledAlignment);
    expect(cubit.state.hasScrolledFromNavigation, isFalse);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments.last);
    await settleScroll(tester);
    await jump;
    expectPosition(7, 0.15);
    expect(cubit.state.navigationStack, same(saved));
    expect(cubit.state.navigationIndex, savedIndex);
  });

  testWidgets('disabling history cancels a queued manual-scroll check', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    final List<NavigationAnchor> saved = cubit.state.navigationStack;

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    changePreference(const HistoryButtonsPreference(val: false));
    await settleScroll(tester);

    expect(cubit.state.hasScrolledFromNavigation, isFalse);
    expect(cubit.state.navigationStack, same(saved));
    final double scrolledAlignment = alignmentOf(3);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, scrolledAlignment);
  });

  testWidgets('disabling history leaves an in-flight comment jump intact', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    final List<NavigationAnchor> saved = cubit.state.navigationStack;
    changePreference(const HistoryButtonsPreference(val: false));
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(cubit.state.navigationStack, same(saved));
    expect(cubit.state.hasScrolledFromNavigation, isFalse);

    final Future<void> jump = cubit.scrollTo(
      index: 7,
      alignment: 0.15,
      recordNavigation: true,
    );
    await settleScroll(tester);
    await jump;
    expectPosition(7, 0.15);
    expect(cubit.state.navigationStack, same(saved));
  });

  testWidgets('enabling history seeds the current reading position', (
    WidgetTester tester,
  ) async {
    await startWithPreferences(
      tester,
      PreferenceState.init().copyWithPreference(
        const HistoryButtonsPreference(val: false),
      ),
    );
    await pumpThread(tester);
    final Future<void> jump = cubit.scrollTo(
      index: 5,
      alignment: 0.15,
      recordNavigation: true,
    );
    await settleScroll(tester);
    await jump;
    expect(cubit.state.navigationStack, isEmpty);

    changePreference(const HistoryButtonsPreference(val: true));
    await settleScroll(tester);
    expect(cubit.state.navigationStack, hasLength(1));
    expect(cubit.state.navigationIndex, 0);
    expect(cubit.state.canNavigateBack, isFalse);

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationIndex, 0);
  });

  testWidgets('enabling history during a jump records only its final landing', (
    WidgetTester tester,
  ) async {
    await startWithPreferences(
      tester,
      PreferenceState.init().copyWithPreference(
        const HistoryButtonsPreference(val: false),
      ),
    );
    await pumpThread(tester);
    final Future<void> jump = cubit.scrollTo(
      index: 7,
      alignment: 0.15,
      recordNavigation: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    changePreference(const HistoryButtonsPreference(val: true));
    await settleScroll(tester);
    await jump;

    expectPosition(7, 0.15);
    expect(cubit.state.navigationStack, hasLength(1));
    expect(cubit.state.navigationIndex, 0);
    expect(cubit.state.canNavigateBack, isFalse);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(7, 0.15);
  });

  testWidgets(
    're-enabling history records only the current disabled position',
    (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.navigateBack();
      await settleScroll(tester);
      final List<NavigationAnchor> saved = cubit.state.navigationStack;
      changePreference(const HistoryButtonsPreference(val: false));
      await settleScroll(tester);

      final Future<void> jump = cubit.scrollTo(
        index: 7,
        alignment: 0.15,
        recordNavigation: true,
      );
      await settleScroll(tester);
      await jump;
      expect(cubit.state.navigationStack, same(saved));

      changePreference(const HistoryButtonsPreference(val: true));
      await settleScroll(tester);
      expect(cubit.state.navigationStack, hasLength(4));
      expect(cubit.state.navigationStack.take(2), saved.take(2));
      expect(cubit.state.navigationStack.last, saved.last);
      expect(cubit.state.navigationIndex, 2);
      expect(cubit.state.canNavigateForward, isTrue);

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -90),
      );
      await settleScroll(tester);
      final double scrolledAlignment = alignmentOf(7);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(7, 0.15);
      cubit.navigateBack();
      await settleScroll(tester);
      expectPosition(3, 0.15);
      cubit.navigateForward();
      await settleScroll(tester);
      expectPosition(7, 0.15);
      cubit.navigateForward();
      await settleScroll(tester);
      expectPosition(7, scrolledAlignment);
      cubit.navigateForward();
      await settleScroll(tester);
      expectPosition(5, 0.15);
    },
  );

  for (final bool jumpToTop in <bool>[true, false]) {
    testWidgets('Back and Forward retrace a long-press jump to the '
        '${jumpToTop ? 'top' : 'bottom'}', (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.itemScrollController.jumpTo(index: 3, alignment: -0.1);
      await settleScroll(tester);
      expectPosition(3, -0.1);

      await tester.longPress(
        find.byIcon(
          jumpToTop ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
        ),
      );
      await settleScroll(tester);
      final int destination = jumpToTop ? 0 : cubit.state.comments.length;
      final int destinationId = jumpToTop ? _storyId : 7;
      expectPosition(destination, 0);
      expect(
        cubit.state.navigationStack.map(
          (NavigationAnchor anchor) => anchor.itemId,
        ),
        <int>[3, destinationId],
      );
      expect(cubit.state.navigationStack.first.alignment, closeTo(-0.1, 0.01));
      expect(cubit.state.navigationStack.last.alignment, 0);
      if (!jumpToTop) {
        expect(
          cubit.state.navigationStack.last.targetComment,
          same(cubit.state.comments.last),
        );
      }

      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(3, -0.1);
      expect(cubit.state.canNavigateBack, isFalse);

      await tester.tap(find.byIcon(Icons.turn_right));
      await settleScroll(tester);
      expectPosition(destination, 0);
      expect(cubit.state.canNavigateForward, isFalse);
      expect(cubit.state.navigationStack, hasLength(2));
    });
  }

  for (final bool jumpToTop in <bool>[true, false]) {
    testWidgets('a long-press jump to the ${jumpToTop ? 'top' : 'bottom'} '
        'after Back clears forward history', (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);

      await tester.longPress(
        find.byIcon(
          jumpToTop ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
        ),
      );
      await settleScroll(tester);
      final int destination = jumpToTop ? 0 : cubit.state.comments.length;
      final int destinationId = jumpToTop ? _storyId : 7;
      expectPosition(destination, 0);
      expect(
        cubit.state.navigationStack.map(
          (NavigationAnchor anchor) => anchor.itemId,
        ),
        <int>[_storyId, 3, destinationId],
      );
      expect(cubit.state.canNavigateForward, isFalse);

      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(3, 0.15);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(0, 0);

      await tester.tap(find.byIcon(Icons.turn_right));
      await settleScroll(tester);
      expectPosition(3, 0.15);
      await tester.tap(find.byIcon(Icons.turn_right));
      await settleScroll(tester);
      expectPosition(destination, 0);
      expect(cubit.state.canNavigateForward, isFalse);
      expect(cubit.state.navigationStack, hasLength(3));
    });
  }

  testWidgets('a search-result jump after Back clears forward history', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);

    // Search results use scrollToComment to jump within the existing thread.
    final Future<void> jump = cubit.scrollToComment(cubit.state.comments.last);
    await settleScroll(tester);
    await jump;
    expect(
      cubit.state.navigationStack.map(
        (NavigationAnchor anchor) => anchor.itemId,
      ),
      <int>[_storyId, 3, 7],
    );
    expect(cubit.state.canNavigateForward, isFalse);
    expect(
      cubit.state.navigationStack.last.targetComment,
      same(cubit.state.comments.last),
    );

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(0, 0);

    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(7, 0.15);
    expect(cubit.state.canNavigateForward, isFalse);
    expect(cubit.state.navigationStack, hasLength(3));
  });

  testWidgets('Back returns to the comment a jump was started from', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(3, 0.15);

    // The Time Machine is opened from a reply below the top of the viewport
    // and one of its ancestors is selected.
    final Comment origin = cubit.state.comments[3];
    final double originAlignment = alignmentOf(4);
    expect(originAlignment, greaterThan(0.5));
    final Future<void> jump = cubit.scrollToComment(
      cubit.state.comments.first,
      origin: origin,
    );
    await settleCommentJump(tester);
    await jump;
    expectPosition(1, 0.15);
    expect(
      cubit.state.navigationStack.map(
        (NavigationAnchor anchor) => anchor.itemId,
      ),
      <int>[_storyId, 3, 4, 1],
    );
    expect(cubit.state.navigationStack[2].targetComment, same(origin));

    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(4, originAlignment);
    expectPosition(3, 0.15);
    expect(cubit.state.navigationIndex, 2);

    // The root above shares this viewport, so Back skips straight past it.
    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(0, 0);
    expect(cubit.state.navigationIndex, 0);

    cubit.navigateForward();
    await settleCommentJump(tester);
    expectPosition(3, 0.15);
    cubit.navigateForward();
    await settleCommentJump(tester);
    expectPosition(1, 0.15);
    expect(cubit.state.navigationIndex, 3);
  });

  testWidgets('a jump from the reading position replaces it with its origin', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -100),
    );
    await settleScroll(tester);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    final Comment origin = cubit.state.comments[3];
    final double originAlignment = alignmentOf(4);

    final Future<void> jump = cubit.scrollToComment(
      cubit.state.comments.first,
      origin: origin,
    );
    await settleCommentJump(tester);
    await jump;
    expect(
      cubit.state.navigationStack.map(
        (NavigationAnchor anchor) => anchor.itemId,
      ),
      <int>[_storyId, 3, 4, 1],
    );
    expect(cubit.state.navigationStack[2].targetComment, same(origin));

    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(4, originAlignment);
    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(3, 0.15);
  });

  testWidgets('an origin outside the viewport falls back to the reading '
      'position', (WidgetTester tester) async {
    await pumpThread(tester);
    final Future<void> jump = cubit.scrollToComment(
      cubit.state.comments[2],
      origin: cubit.state.comments.last,
    );
    await settleCommentJump(tester);
    await jump;

    expect(cubit.state.navigationStack.first.itemId, _storyId);
    expect(cubit.state.navigationStack.first.targetComment, isNull);
    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(0, 0);
  });

  testWidgets('repeating the next root skip after Back replaces its future', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationStack, hasLength(3));
    expect(cubit.state.canNavigateForward, isFalse);

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);
  });

  for (final bool skipUp in <bool>[true, false]) {
    testWidgets(
      'tapping skip ${skipUp ? 'up' : 'down'} clears forward history',
      (WidgetTester tester) async {
        await pumpThread(tester);
        for (int i = 0; i < 3; i++) {
          cubit.scrollToNextRoot();
          await settleScroll(tester);
        }
        cubit.navigateBack();
        await settleScroll(tester);
        if (!skipUp) {
          cubit.navigateBack();
          await settleScroll(tester);
        }
        final int origin = skipUp ? 5 : 3;
        expectPosition(origin, 0.15);
        expect(cubit.state.canNavigateForward, isTrue);

        await tester.tap(
          find.byIcon(
            skipUp ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          ),
        );
        await settleScroll(tester);
        final int destination = skipUp ? 3 : 5;
        expectPosition(destination, 0.15);
        expect(cubit.state.canNavigateForward, isFalse);
        expect(cubit.state.navigationStack, hasLength(skipUp ? 4 : 3));

        cubit.navigateBack();
        await settleScroll(tester);
        expectPosition(origin, 0.15);
        cubit.navigateForward();
        await settleScroll(tester);
        expectPosition(destination, 0.15);
        expect(cubit.state.canNavigateForward, isFalse);
      },
    );
  }

  testWidgets('long pressing at the current endpoint clears forward history', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    await tester.longPress(find.byIcon(Icons.keyboard_arrow_down));
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    expect(cubit.state.canNavigateForward, isTrue);

    await tester.longPress(find.byIcon(Icons.keyboard_arrow_up));
    await settleScroll(tester);
    expectPosition(0, 0);
    expect(cubit.state.navigationStack, hasLength(1));
    expect(cubit.state.canNavigateForward, isFalse);
  });

  for (final bool arriveWithForward in <bool>[false, true]) {
    for (final double dragDy in <double>[-90, 90]) {
      testWidgets(
        'Back returns to the ${arriveWithForward ? 'Forward' : 'Back'} '
        'landing before older history after scrolling '
        '${dragDy < 0 ? 'down' : 'up'}',
        (WidgetTester tester) async {
          await pumpThread(tester);
          cubit.scrollToNextRoot();
          await settleScroll(tester);
          cubit.scrollToNextRoot();
          await settleScroll(tester);
          cubit.navigateBack();
          await settleScroll(tester);
          if (arriveWithForward) {
            cubit.navigateBack();
            await settleScroll(tester);
            cubit.navigateForward();
            await settleScroll(tester);
          }
          expectPosition(3, 0.15);
          expect(cubit.state.hasScrolledFromNavigation, isFalse);

          await tester.drag(
            find.byType(ScrollablePositionedList),
            Offset(0, dragDy),
          );
          await settleScroll(tester);
          final double scrolledAlignment = alignmentOf(3);
          expect(scrolledAlignment, isNot(closeTo(0.15, 0.01)));
          expect(cubit.state.hasScrolledFromNavigation, isTrue);
          expect(cubit.state.navigationStack, hasLength(3));

          await tester.tap(find.byIcon(Icons.turn_left));
          await settleScroll(tester);
          expectPosition(3, 0.15);
          expect(cubit.state.navigationIndex, 1);
          expect(cubit.state.navigationStack, hasLength(4));
          expect(cubit.state.hasScrolledFromNavigation, isFalse);

          await tester.tap(find.byIcon(Icons.turn_left));
          await settleScroll(tester);
          expectPosition(0, 0);
          await tester.tap(find.byIcon(Icons.turn_right));
          await settleScroll(tester);
          expectPosition(3, 0.15);
          await tester.tap(find.byIcon(Icons.turn_right));
          await settleScroll(tester);
          expectPosition(3, scrolledAlignment);
          await tester.tap(find.byIcon(Icons.turn_right));
          await settleScroll(tester);
          expectPosition(5, 0.15);
          expect(cubit.state.navigationStack, hasLength(4));
        },
      );
    }
  }

  testWidgets('scrolling away from the earliest stop enables Back to it', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    expect(cubit.state.navigationIndex, 0);
    expect(cubit.state.canNavigateBack, isFalse);

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -80),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(0);
    expect(cubit.state.canNavigateBack, isTrue);

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(0, 0);
    expect(cubit.state.navigationIndex, 0);
    expect(cubit.state.canNavigateBack, isFalse);
    expect(cubit.state.navigationStack, hasLength(3));
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(0, scrolledAlignment);
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(3, 0.15);
  });

  testWidgets('Back preserves different offsets within the same comment', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    unawaited(
      cubit.scrollTo(index: 7, alignment: 0.15, recordNavigation: true),
    );
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    cubit.navigateForward();
    await settleScroll(tester);

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(7);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(7, 0.15);
    expect(cubit.state.navigationStack, hasLength(3));
    expect(cubit.state.navigationStack[1].itemId, 7);
    expect(cubit.state.navigationStack[2].itemId, 7);
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(7, scrolledAlignment);
  });

  testWidgets('manually returning to the landing adds no history stop', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    expect(cubit.state.hasScrolledFromNavigation, isTrue);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, 90),
    );
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(cubit.state.hasScrolledFromNavigation, isFalse);

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(0, 0);
    expect(cubit.state.navigationStack, hasLength(2));
  });

  testWidgets('a new jump after manual scrolling retains its landing', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(3);

    await tester.longPress(find.byIcon(Icons.keyboard_arrow_down));
    await settleScroll(tester);
    expectPosition(7, 0);
    expect(cubit.state.navigationStack, hasLength(4));
    expect(cubit.state.navigationStack.last.itemId, 7);
    expect(cubit.state.canNavigateForward, isFalse);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, scrolledAlignment);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(0, 0);
  });

  testWidgets(
    'Forward retains the landing and manual position before its tail',
    (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.navigateBack();
      await settleScroll(tester);
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -90),
      );
      await settleScroll(tester);
      final double scrolledAlignment = alignmentOf(3);

      await tester.tap(find.byIcon(Icons.turn_right));
      await settleScroll(tester);
      expectPosition(5, 0.15);
      expect(cubit.state.navigationStack, hasLength(4));
      expect(cubit.state.hasScrolledFromNavigation, isFalse);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(3, scrolledAlignment);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(3, 0.15);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(0, 0);
    },
  );

  testWidgets('Back returns to the landing after mouse wheel scrolling', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(ScrollablePositionedList)),
        scrollDelta: const Offset(0, 90),
      ),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(3);
    expect(scrolledAlignment, isNot(closeTo(0.15, 0.01)));
    expect(cubit.state.hasScrolledFromNavigation, isTrue);

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(cubit.state.navigationStack, hasLength(3));
    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(3, scrolledAlignment);
  });

  testWidgets('ordinary scrolling does not record navigation', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    unawaited(cubit.scrollTo(index: 3));
    await settleScroll(tester);
    expectPosition(3, 0);
    expect(cubit.state.navigationStack, isEmpty);
  });

  testWidgets('jumping to the current endpoint does not add history', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    await tester.longPress(find.byIcon(Icons.keyboard_arrow_up));
    await settleScroll(tester);
    expectPosition(0, 0);
    expect(cubit.state.navigationStack, isEmpty);
  });

  test('an unattached scroll does not record navigation', () async {
    await cubit.scrollTo(index: 0, recordNavigation: true);
    expect(cubit.state.navigationStack, isEmpty);
  });

  for (final bool forward in <bool>[false, true]) {
    testWidgets(
      '${forward ? 'Forward' : 'Back'} skips stops for the same viewport',
      (WidgetTester tester) async {
        await pumpThread(tester);
        cubit.itemScrollController.jumpTo(index: 3, alignment: 0.15);
        await settleScroll(tester);
        final NavigationAnchor replyAnchor = NavigationAnchor(
          itemId: 2,
          alignment: alignmentOf(2),
        );
        cubit.itemScrollController.jumpTo(
          index: forward ? 0 : 5,
          alignment: forward ? 0 : 0.15,
        );
        await settleScroll(tester);
        cubit.emit(
          cubit.state.copyWith(
            navigationStack: <NavigationAnchor>[
              const NavigationAnchor(itemId: _storyId, alignment: 0),
              replyAnchor,
              const NavigationAnchor(itemId: 3, alignment: 0.15),
              const NavigationAnchor(itemId: 5, alignment: 0.15),
            ],
            navigationIndex: forward ? 0 : 3,
          ),
        );
        await settleScroll(tester);
        final Finder button = find.byIcon(
          forward ? Icons.turn_right : Icons.turn_left,
        );

        await tester.tap(button);
        await settleScroll(tester);
        expectPosition(3, 0.15);
        await tester.tap(button);
        await settleScroll(tester);
        expectPosition(forward ? 5 : 0, forward ? 0.15 : 0);
        expect(cubit.state.navigationIndex, forward ? 3 : 0);
      },
    );

    testWidgets(
      '${forward ? 'Forward' : 'Back'} skips removed comments in one tap',
      (WidgetTester tester) async {
        await pumpThread(tester);
        cubit.itemScrollController.jumpTo(
          index: forward ? 0 : 5,
          alignment: forward ? 0 : 0.15,
        );
        await settleScroll(tester);
        cubit.emit(
          cubit.state.copyWith(
            navigationStack: const <NavigationAnchor>[
              NavigationAnchor(itemId: _storyId, alignment: 0),
              NavigationAnchor(itemId: 999, alignment: 0.15),
              NavigationAnchor(itemId: 5, alignment: 0.15),
            ],
            navigationIndex: forward ? 0 : 2,
          ),
        );
        await settleScroll(tester);

        await tester.tap(
          find.byIcon(forward ? Icons.turn_right : Icons.turn_left),
        );
        await settleScroll(tester);
        expectPosition(forward ? 5 : 0, forward ? 0.15 : 0);
        expect(cubit.state.navigationIndex, forward ? 1 : 0);
      },
    );
  }

  testWidgets('exhausting missing Back stops preserves the current landing', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    unawaited(
      cubit.scrollTo(index: 5, alignment: 0.15, recordNavigation: true),
    );
    await settleScroll(tester);
    cubit.emit(
      cubit.state.copyWith(
        navigationStack: const <NavigationAnchor>[
          NavigationAnchor(itemId: 999, alignment: 0.15),
          NavigationAnchor(itemId: 5, alignment: 0.15),
        ],
        navigationIndex: 1,
      ),
    );
    unawaited(cubit.scrollTo(index: 5, alignment: 0.15));
    await settleScroll(tester);

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationStack, hasLength(1));
    expect(cubit.state.navigationStack.single.itemId, 5);
    expect(cubit.state.navigationIndex, 0);
    expect(cubit.state.canNavigateBack, isFalse);

    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -90),
    );
    await settleScroll(tester);
    expect(cubit.state.canNavigateBack, isTrue);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationIndex, 0);
  });

  testWidgets(
    'exhausting missing Forward stops preserves the current landing',
    (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.navigateBack();
      await settleScroll(tester);
      cubit.emit(
        cubit.state.copyWith(
          navigationStack: const <NavigationAnchor>[
            NavigationAnchor(itemId: _storyId, alignment: 0),
            NavigationAnchor(itemId: 999, alignment: 0.15),
          ],
          navigationIndex: 0,
        ),
      );
      unawaited(cubit.scrollTo(index: 0));
      await settleScroll(tester);

      await tester.tap(find.byIcon(Icons.turn_right));
      await settleScroll(tester);
      expectPosition(0, 0);
      expect(cubit.state.navigationStack, hasLength(1));
      expect(cubit.state.navigationStack.single.itemId, _storyId);
      expect(cubit.state.navigationIndex, 0);
      expect(cubit.state.canNavigateForward, isFalse);

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -80),
      );
      await settleScroll(tester);
      expect(cubit.state.canNavigateBack, isTrue);
      await tester.tap(find.byIcon(Icons.turn_left));
      await settleScroll(tester);
      expectPosition(0, 0);
      expect(cubit.state.navigationIndex, 0);
    },
  );

  testWidgets('Forward skips nearly identical offsets within a comment', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.emit(
      cubit.state.copyWith(
        navigationStack: const <NavigationAnchor>[
          NavigationAnchor(itemId: _storyId, alignment: 0),
          NavigationAnchor(itemId: 3, alignment: 0.15),
          NavigationAnchor(itemId: 3, alignment: 0.154),
          NavigationAnchor(itemId: 5, alignment: 0.15),
        ],
        navigationIndex: 0,
      ),
    );
    await settleScroll(tester);
    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(3, 0.15);

    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationIndex, 3);
  });

  testWidgets('repeating a visible search target adds no duplicate stop', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(cubit.state.canNavigateForward, isTrue);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[2]);
    await settleScroll(tester);
    await jump;
    expectPosition(3, 0.15);
    expect(cubit.state.navigationStack, hasLength(2));
    expect(cubit.state.canNavigateForward, isFalse);

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(0, 0);
    await tester.tap(find.byIcon(Icons.turn_right));
    await settleScroll(tester);
    expectPosition(3, 0.15);
  });

  testWidgets('a same-comment endpoint jump preserves meaningful offsets', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    unawaited(
      cubit.scrollTo(index: 7, alignment: 0.15, recordNavigation: true),
    );
    await settleScroll(tester);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -150),
    );
    await settleScroll(tester);
    final double scrolledAlignment = alignmentOf(7);
    expect(scrolledAlignment.abs(), greaterThan(0.01));

    await tester.longPress(find.byIcon(Icons.keyboard_arrow_down));
    await settleScroll(tester);
    expectPosition(7, 0);
    expect(cubit.state.navigationStack, hasLength(4));

    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(7, scrolledAlignment);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(7, 0.15);
    await tester.tap(find.byIcon(Icons.turn_left));
    await settleScroll(tester);
    expectPosition(0, 0);
  });

  testWidgets('later jumps retain the selected comment in each history item', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    final Comment firstTarget = cubit.state.comments[2];
    final Comment secondTarget = cubit.state.comments[4];
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);

    expect(
      cubit.state.navigationStack.map((NavigationAnchor item) => item.itemId),
      <int>[_storyId, 3, 5],
    );
    expect(cubit.state.navigationStack[1].targetComment, same(firstTarget));
    expect(cubit.state.navigationStack[2].targetComment, same(secondTarget));
    final List<NavigationAnchor> saved = cubit.state.navigationStack;

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(cubit.state.canNavigateForward, isTrue);
    expect(cubit.state.navigationStack, same(saved));
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationStack, same(saved));
  });

  testWidgets(
    'Back targets the selected comment after nearby row heights change',
    (WidgetTester tester) async {
      await pumpThread(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);
      cubit.scrollToNextRoot();
      await settleScroll(tester);

      commentHeights[2] = 160;
      cubit.emit(
        cubit.state.copyWith(
          comments: cubit.state.comments
              .map(
                (Comment comment) =>
                    comment.id == 2 ? comment.copyWith(isNew: true) : comment,
              )
              .toList(),
        ),
      );
      await settleScroll(tester);
      unawaited(cubit.scrollTo(index: 5, alignment: 0.15));
      await settleScroll(tester);

      cubit.navigateBack();
      await settleScroll(tester);
      expectPosition(3, 0.15);
      expect(cubit.state.navigationStack[1].targetComment?.id, 3);
      cubit.navigateForward();
      await settleScroll(tester);
      expectPosition(5, 0.15);
    },
  );

  testWidgets('history resolves its target comment after comments move', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    final List<NavigationAnchor> saved = cubit.state.navigationStack;
    final Map<int, Comment> comments = <int, Comment>{
      for (final Comment comment in cubit.state.comments) comment.id: comment,
    };
    comments[3] = comments[3]!.copyWith(isNew: true);
    cubit.emit(
      cubit.state.copyWith(
        comments: <int>[
          1,
          2,
          5,
          6,
          3,
          4,
          7,
        ].map((int id) => comments[id]!).toList(),
      ),
    );
    await settleScroll(tester);
    unawaited(cubit.scrollTo(index: 3, alignment: 0.15));
    await settleScroll(tester);

    cubit.navigateBack();
    await settleScroll(tester);
    expect(cubit.state.comments[4].id, 3);
    expect(cubit.state.comments[4].isNew, isTrue);
    expectPosition(5, 0.15);
    expect(cubit.state.navigationStack, same(saved));
    cubit.navigateForward();
    await settleScroll(tester);
    expect(cubit.state.comments[2].id, 5);
    expectPosition(3, 0.15);
    expect(cubit.state.navigationStack, same(saved));
  });

  testWidgets('search expands the first root before scrolling to its reply', (
    WidgetTester tester,
  ) async {
    commentHeights[1] = 490;
    cubit.globalKeys[1] = GlobalKey();
    cubit.globalKeys[2] = GlobalKey();
    cubit.collapse(cubit.state.comments.first);
    await pumpThread(tester, animateRoots: true);
    expect(cubit.state.comments[1].isHiddenByUser, isTrue);

    // The list can report the old position even after the tile moves.
    final Rect viewport = tester.getRect(find.byType(ScrollablePositionedList));
    final Finder root = find.byKey(cubit.globalKeys[1]!);
    final double rootTop = tester.getTopLeft(root).dy;
    final double destination = viewport.top + viewport.height * 0.15;
    double replyTop() => tester.getTopLeft(find.text('Comment 2')).dy;

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[1]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(root).height, inExclusiveRange(40, 490));
    expect(tester.getTopLeft(root).dy, rootTop);

    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(root).height, 490);
    expect(tester.getTopLeft(root).dy, rootTop);
    final double expandedTop = replyTop();
    expect(expandedTop, rootTop + 490);

    await tester.pump();
    await tester.pump();
    await tester.pump(AppDurations.ms200);
    expect(replyTop(), inExclusiveRange(destination, expandedTop));
    await settleCommentJump(tester);
    await jump;

    expect(replyTop(), closeTo(destination, 1));
    expectPosition(2, 0.15);
    cubit.navigateBack();
    await settleCommentJump(tester);
    expectPosition(0, 0);
  });

  testWidgets('Back during expansion cancels the pending search scroll', (
    WidgetTester tester,
  ) async {
    cubit.globalKeys[1] = GlobalKey();
    cubit.globalKeys[2] = GlobalKey();
    cubit.collapse(cubit.state.comments.first);
    await pumpThread(tester, animateRoots: true);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[1]);
    await tester.pump();
    await tester.pump(AppDurations.ms100);
    expect(cubit.state.comments.first.isCollapsedByUser, isFalse);
    cubit.navigateBack();
    await settleCommentJump(tester);
    await jump;

    expectPosition(0, 0);
    expect(cubit.state.canNavigateForward, isTrue);
  });

  for (final bool hasTargetKey in <bool>[false, true]) {
    testWidgets('Back reveals a saved target hidden by its collapsed parent '
        '${hasTargetKey ? 'with' : 'without'} a target key', (
      WidgetTester tester,
    ) async {
      await pumpThread(tester);
      final Future<void> jump = cubit.scrollToComment(cubit.state.comments[3]);
      await settleScroll(tester);
      await jump;
      unawaited(
        cubit.scrollTo(index: 7, alignment: 0.15, recordNavigation: true),
      );
      await settleScroll(tester);
      final List<NavigationAnchor> saved = cubit.state.navigationStack;
      expect(saved[1].targetComment?.id, 4);
      if (hasTargetKey) cubit.globalKeys[4] = GlobalKey();
      cubit.collapse(cubit.state.comments[2]);
      await settleScroll(tester);
      expect(cubit.state.comments[3].isHiddenByUser, isTrue);
      unawaited(cubit.scrollTo(index: 7, alignment: 0.15));
      await settleScroll(tester);

      await tester.tap(find.byIcon(Icons.turn_left));
      await settleCommentJump(tester);
      expect(cubit.state.comments[2].isCollapsedByUser, isFalse);
      expect(cubit.state.comments[3].isHiddenByUser, isFalse);
      expectPosition(4, 0.15);
      expect(cubit.state.navigationStack, same(saved));
      expect(cubit.state.canNavigateForward, isTrue);
      await tester.tap(find.byIcon(Icons.turn_right));
      await settleCommentJump(tester);
      expectPosition(7, 0.15);
      expect(cubit.state.navigationStack, same(saved));
    });
  }

  testWidgets('rapid Forward cancels an unfinished Back comment jump', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[3]);
    await settleScroll(tester);
    await jump;
    unawaited(
      cubit.scrollTo(index: 7, alignment: 0.15, recordNavigation: true),
    );
    await settleScroll(tester);
    final List<NavigationAnchor> saved = cubit.state.navigationStack;

    cubit
      ..navigateBack()
      ..navigateForward();
    await settleCommentJump(tester);
    expectPosition(7, 0.15);
    expect(cubit.state.navigationIndex, 2);
    expect(cubit.state.navigationStack, same(saved));
  });

  testWidgets(
    'a target removed during its jump does not unfold a stale comment',
    (WidgetTester tester) async {
      cubit.emit(
        cubit.state.copyWith(
          comments: cubit.state.comments
              .map(
                (Comment comment) => comment.id == 4
                    ? comment.copyWith(isCollapsedByUser: true)
                    : comment,
              )
              .toList(),
        ),
      );
      await pumpThread(tester);
      final Future<void> jump = cubit.scrollToComment(cubit.state.comments[3]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      cubit.emit(
        cubit.state.copyWith(
          comments: cubit.state.comments
              .where((Comment comment) => comment.id != 4)
              .toList(),
        ),
      );
      await settleScroll(tester);
      await jump;
      expect(
        cubit.state.comments.any((Comment comment) => comment.id == 4),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a target replaced during its jump keeps its latest state', (
    WidgetTester tester,
  ) async {
    cubit.emit(
      cubit.state.copyWith(
        comments: cubit.state.comments
            .map(
              (Comment comment) => comment.id == 4
                  ? comment.copyWith(isCollapsedByUser: true)
                  : comment,
            )
            .toList(),
      ),
    );
    await pumpThread(tester);
    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[3]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    cubit.emit(
      cubit.state.copyWith(
        comments: cubit.state.comments.map((Comment comment) {
          if (comment.id == 4) {
            return comment.copyWith(
              isCollapsedByUser: false,
              isHiddenByUser: true,
              isNew: true,
            );
          }
          return comment.id == 3
              ? comment.copyWith(isCollapsedByUser: true)
              : comment;
        }).toList(),
      ),
    );
    await settleCommentJump(tester);
    await jump;
    expect(cubit.state.comments[2].isCollapsedByUser, isFalse);
    expect(cubit.state.comments[3].isHiddenByUser, isFalse);
    expect(cubit.state.comments[3].isNew, isTrue);
  });

  testWidgets('comment flash is visible within 300 ms of the settled jump', (
    WidgetTester tester,
  ) async {
    cubit.globalKeys[3] = GlobalKey();
    await pumpThread(tester);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[2]);
    await settleScroll(tester);
    expectPosition(3, 0.15);
    expect(find.byType(ShineOverlay), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(ShineOverlay), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(ShineOverlay), findsOneWidget);

    await jump;
    await tester.pumpAndSettle();
    expect(find.byType(ShineOverlay), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a superseding jump cancels the pending comment flash', (
    WidgetTester tester,
  ) async {
    cubit.globalKeys[3] = GlobalKey();
    await pumpThread(tester);

    final Future<void> jump = cubit.scrollToComment(cubit.state.comments[2]);
    await settleScroll(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(ShineOverlay), findsNothing);

    final Future<void> nextJump = cubit.scrollTo(index: 5, alignment: 0.15);
    await settleScroll(tester);
    await jump;
    await nextJump;
    expectPosition(5, 0.15);
    expect(find.byType(ShineOverlay), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final bool scrollDown in <bool>[false, true]) {
    testWidgets(
      'comment shine follows manual scrolling ${scrollDown ? 'down' : 'up'}',
      (WidgetTester tester) async {
        final GlobalKey captureKey = GlobalKey();
        final GlobalKey targetKey = GlobalKey();
        cubit.globalKeys[3] = targetKey;
        await pumpThread(
          tester,
          captureKey: captureKey,
          theme: ThemeData.dark(),
        );
        final Future<void> jump = cubit.scrollToComment(
          cubit.state.comments[2],
        );
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (find.byType(ShineOverlay).evaluate().isNotEmpty) break;
        }
        expect(find.byType(ShineOverlay), findsOneWidget);
        // Let the gentle flash fade in before sampling its painted pixels.
        await tester.pump(const Duration(milliseconds: 200));
        final Finder capture = find.byKey(captureKey);
        final Offset origin = tester.getTopLeft(capture);
        final Rect before = tester
            .getRect(find.byKey(targetKey))
            .shift(-origin);

        // Keep the pointer down so the later comparison cannot include fling
        // movement while waiting for the shine to finish.
        final double direction = scrollDown ? -1 : 1;
        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(find.byType(ScrollablePositionedList)),
        );
        await gesture.moveBy(Offset(0, direction * 20));
        await tester.pump();
        await gesture.moveBy(Offset(0, direction * 120));
        await tester.pump(const Duration(milliseconds: 16));
        final Rect after = tester.getRect(find.byKey(targetKey)).shift(-origin);
        expect((after.top - before.top).abs(), greaterThan(100));
        final Uint8List shining = await capturePixels(tester, captureKey);

        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byType(ShineOverlay), findsNothing);
        expect(tester.getRect(find.byKey(targetKey)).shift(-origin), after);
        final Uint8List baseline = await capturePixels(tester, captureKey);
        final Size size = tester.getSize(capture);
        final Rect newBand = scrollDown
            ? Rect.fromLTRB(after.left, after.top, after.right, before.top)
            : Rect.fromLTRB(
                after.left,
                before.bottom,
                after.right,
                after.bottom,
              );
        final Rect abandonedBand = scrollDown
            ? Rect.fromLTRB(
                before.left,
                after.bottom,
                before.right,
                before.bottom,
              )
            : Rect.fromLTRB(before.left, before.top, before.right, after.top);
        expect(
          changedPixels(
            shining,
            baseline,
            newBand.deflate(4),
            width: size.width.round(),
            height: size.height.round(),
          ),
          greaterThan(100),
          reason: 'The shine should paint in the newly occupied comment area',
        );
        expect(
          changedPixels(
            shining,
            baseline,
            abandonedBand.deflate(4),
            width: size.width.round(),
            height: size.height.round(),
          ),
          0,
          reason:
              'The shine should leave no paint at the former screen position',
        );
        await gesture.up();
        await jump;
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('Back returns one prior position per root skip', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(3, 0.15);

    cubit.scrollToNextRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(3, 0.15);

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(0, 0);

    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(3, 0.15);
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(5, 0.15);
  });

  for (final int index in <int>[0, 1]) {
    testWidgets('previous-root skip signals the boundary from '
        '${index == 0 ? 'the header' : 'the first root'}', (
      WidgetTester tester,
    ) async {
      await pumpThread(tester);
      final double alignment = index == 0 ? 0 : 0.15;
      cubit.itemScrollController.jumpTo(index: index, alignment: alignment);
      await settleScroll(tester);
      final List<NavigationAnchor> saved = cubit.state.navigationStack;
      int boundarySignals = 0;

      cubit.scrollToPreviousRoot(onNoPreviousRoot: () => boundarySignals++);
      await settleScroll(tester);

      expect(boundarySignals, 1);
      expectPosition(index, alignment);
      expect(cubit.state.navigationStack, same(saved));
    });
  }

  testWidgets('previous-root skip signals the boundary in an empty thread', (
    WidgetTester tester,
  ) async {
    cubit.emit(cubit.state.copyWith(comments: <Comment>[]));
    await pumpThread(tester);
    int boundarySignals = 0;

    cubit.scrollToPreviousRoot(onNoPreviousRoot: () => boundarySignals++);
    await settleScroll(tester);

    expect(boundarySignals, 1);
    expectPosition(0, 0);
    expect(cubit.state.navigationStack, isEmpty);
  });

  testWidgets('previous-root skip does not signal when a root is available', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 3, alignment: 0.15);
    await settleScroll(tester);
    int boundarySignals = 0;

    cubit.scrollToPreviousRoot(onNoPreviousRoot: () => boundarySignals++);
    await settleScroll(tester);

    expect(boundarySignals, 0);
    expectPosition(1, 0.15);
  });

  for (final String skippedRoot in <String>['collapsed', 'deleted', 'dead']) {
    testWidgets(
      'previous-root skip signals after skipping the only $skippedRoot root',
      (WidgetTester tester) async {
        changePreference(
          const SkipButtonsIgnoreCollapsedCommentsPreference(val: true),
        );
        final Comment firstRoot = Comment.fromJson(<String, dynamic>{
          'id': 1,
          'parent': _storyId,
          'by': 'someone',
          'text': 'Comment 1',
          'deleted': skippedRoot == 'deleted',
          'dead': skippedRoot == 'dead',
        }).copyWith(isCollapsedByUser: skippedRoot == 'collapsed');
        cubit.emit(
          cubit.state.copyWith(
            comments: <Comment>[firstRoot, ...cubit.state.comments.skip(1)],
          ),
        );
        await pumpThread(tester);
        cubit.itemScrollController.jumpTo(index: 3, alignment: 0.15);
        await settleScroll(tester);
        final List<NavigationAnchor> saved = cubit.state.navigationStack;
        int boundarySignals = 0;

        cubit.scrollToPreviousRoot(onNoPreviousRoot: () => boundarySignals++);
        await settleScroll(tester);

        expect(boundarySignals, 1);
        expectPosition(3, 0.15);
        expect(cubit.state.navigationStack, same(saved));
      },
    );
  }

  testWidgets('Back and Forward retrace previous-root skips once per stop', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 7, alignment: 0.15);
    await settleScroll(tester);

    cubit.scrollToPreviousRoot();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    cubit.scrollToPreviousRoot();
    await settleScroll(tester);
    expectPosition(3, 0.15);

    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    cubit.navigateBack();
    await settleScroll(tester);
    expectPosition(7, 0.15);

    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(5, 0.15);
    cubit.navigateForward();
    await settleScroll(tester);
    expectPosition(3, 0.15);
  });
}
