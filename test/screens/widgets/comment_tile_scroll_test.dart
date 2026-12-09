import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../mocks/mocks.dart';

class _Filter extends MockCubit<FilterState> implements FilterCubit {}

class _Preference extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _Blocklist extends MockCubit<BlocklistState> implements BlocklistCubit {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Offline extends Mock implements OfflineRepository {}

class _Web extends Mock implements HackerNewsWebRepository {}

class _CollapseStates extends Mock implements CollapseStateCacheRepository {}

class _Lifecycle extends Mock implements AppLifecycleService {}

void main() {
  late CommentsCubit cubit;
  late _Preference preference;
  late _Blocklist blocklist;
  late _Auth auth;
  late StreamController<AppLifecycleState> lifecycle;

  setUp(() {
    HapticFeedbackUtils.enabled = false;
    locator.registerSingleton<Logger>(MockLogger());
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    final _Filter filter = _Filter();
    when(() => filter.state).thenReturn(FilterState.init());
    preference = _Preference();
    when(() => preference.state).thenReturn(
      PreferenceState.init().copyWithPreference(
        const CollapseModePreference(val: true),
      ),
    );
    blocklist = _Blocklist();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    auth = _Auth();
    when(() => auth.state).thenReturn(const AuthState.init());
    final _Lifecycle appLifecycle = _Lifecycle();
    when(() => appLifecycle.stream).thenAnswer((_) => lifecycle.stream);
    final _CollapseStates cache = _CollapseStates();
    when(() => cache.saveStoryStates(any(), any())).thenAnswer((_) async {});
    final String rootText = List<String>.filled(
      35,
      'Six years ago, the HN comment inspired me to study mathematics.',
    ).join('\n\n');
    final Story root = Story.fromJson(<String, dynamic>{
      'id': 100,
      'by': 'author',
      'title': 'A long story',
      'text': rootText,
    });
    cubit = CommentsCubit(
      filterCubit: filter,
      preferenceCubit: preference,
      isOfflineReading: false,
      item: BuildableStory.fromStory(
        root,
        elements: <LinkifyElement>[TextElement(rootText)],
      ),
      defaultFetchMode: FetchMode.eager,
      defaultCommentsOrder: CommentsOrder.natural,
      commentCache: CommentCache(),
      offlineRepository: _Offline(),
      hackerNewsRepository: MockHackerNewsRepository(),
      hackerNewsWebRepository: _Web(),
      collapseStateCacheRepository: cache,
      appLifecycleService: appLifecycle,
    );
    final String commentText = List<String>.filled(
      30,
      'Congratulations on a terrific accomplishment.',
    ).join('\n');
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[
          for (int id = 1; id <= 5; id++)
            BuildableComment.fromComment(
              Comment.fromJson(<String, dynamic>{
                'id': id,
                'parent': 100,
                'by': 'reader$id',
                'text': id == 1 ? commentText : 'Comment $id',
              }),
              elements: <LinkifyElement>[
                TextElement(id == 1 ? commentText : 'Comment $id'),
              ],
            ),
        ],
        status: CommentsStatus.allLoaded,
      ),
    );
  });

  tearDown(() async {
    await cubit.close();
    await lifecycle.close();
    await locator.reset();
    HapticFeedbackUtils.enabled = true;
  });

  Future<void> pumpThread(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<CommentsCubit>.value(value: cubit),
          BlocProvider<PreferenceCubit>.value(value: preference),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<AuthBloc>.value(value: auth),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: BlocBuilder<CommentsCubit, CommentsState>(
              builder: (BuildContext context, CommentsState state) =>
                  ScrollablePositionedList.builder(
                    physics: const ClampingScrollPhysics(),
                    itemScrollController: cubit.itemScrollController,
                    itemPositionsListener: cubit.itemPositionsListener,
                    itemCount: state.comments.length + 2,
                    itemBuilder: (BuildContext context, int index) {
                      if (index == 0) {
                        return ItemText(
                          item: state.item,
                          textScaler: TextScaler.noScaling,
                          selectable: true,
                        );
                      }
                      if (index > state.comments.length) {
                        return const SizedBox(height: 600);
                      }
                      final Comment comment = state.comments[index - 1];
                      if (comment.isHiddenByUser) {
                        return const SizedBox.shrink();
                      }
                      return CommentTile(
                        key: ValueKey<int>(comment.id),
                        comment: comment,
                        fetchMode: FetchMode.eager,
                        index: index - 1,
                      );
                    },
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settleCollapse(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
  }

  double leadingEdge() => cubit.itemPositionsListener.itemPositions.value
      .singleWhere((ItemPosition position) => position.index == 1)
      .itemLeadingEdge;

  for (final double alignment in <double>[-.02, 0, .05, .4]) {
    testWidgets('collapse and expand preserve a visible tile at $alignment', (
      WidgetTester tester,
    ) async {
      await pumpThread(tester);
      cubit.itemScrollController.jumpTo(index: 1, alignment: alignment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('reader1'));
      await settleCollapse(tester);
      expect(cubit.state.comments.first.isCollapsedByUser, isTrue);
      expect(leadingEdge(), closeTo(alignment, .01));
      await tester.tap(find.text('reader1'));
      await settleCollapse(tester);
      expect(cubit.state.comments.first.isCollapsedByUser, isFalse);
      expect(leadingEdge(), closeTo(alignment, .01));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('collapse reveals a tile that disappears above the viewport', (
    WidgetTester tester,
  ) async {
    await pumpThread(tester);
    cubit.itemScrollController.jumpTo(index: 1, alignment: -.5);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 150));
    await settleCollapse(tester);
    expect(cubit.state.comments.first.isCollapsedByUser, isTrue);
    expect(leadingEdge(), closeTo(.15, .01));
    expect(tester.takeException(), isNull);
  });
}
