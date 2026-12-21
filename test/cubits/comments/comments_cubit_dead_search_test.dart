import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/services.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart' show AppLifecycleState;
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _Filter extends MockCubit<FilterState> implements FilterCubit {}

class _Preferences extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _Blocklist extends MockCubit<BlocklistState> implements BlocklistCubit {}

class _Offline extends Mock implements OfflineRepository {}

class _Web extends Mock implements HackerNewsWebRepository {}

class _Collapse extends Mock implements CollapseStateCacheRepository {}

class _Lifecycle extends Mock implements AppLifecycleService {}

Comment _comment(
  int id, {
  required String text,
  String author = 'author',
  bool dead = false,
}) => Comment.fromJson(<String, dynamic>{
  'id': id,
  'parent': 100,
  'by': author,
  'text': text,
  'dead': dead,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferenceState preferences;
  late CommentsCubit cubit;

  final Comment alive = _comment(1, text: 'A live comment about Rust');
  final Comment deadByOp = _comment(
    2,
    text: 'A killed comment about Rust',
    author: 'op',
    dead: true,
  );
  final Comment deadByOther = _comment(
    3,
    text: 'A killed comment about Go',
    author: 'other',
    dead: true,
  );

  List<int> matched() =>
      cubit.state.matchedComments.map((Comment comment) => comment.id).toList();

  void showDead({required bool enabled}) {
    preferences = PreferenceState.init()
        .copyWithPreference(
          const PreserveCollapseStateAfterScreenExit(val: false),
        )
        .copyWithPreference(
          const PersistCollapseStateAcrossSessions(val: false),
        )
        .copyWithPreference(ShowDeadPreference(val: enabled))
        .copyWith(status: Status.success);
  }

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    showDead(enabled: true);
    final _Preferences preferenceCubit = _Preferences();
    when(() => preferenceCubit.state).thenAnswer((_) => preferences);
    final _Blocklist blocklistCubit = _Blocklist();
    when(
      () => blocklistCubit.state,
    ).thenReturn(const BlocklistState(blocklist: <String>[]));
    final _Filter filter = _Filter();
    when(() => filter.state).thenReturn(FilterState.init());
    final _Lifecycle lifecycle = _Lifecycle();
    when(
      () => lifecycle.stream,
    ).thenAnswer((_) => const Stream<AppLifecycleState>.empty());
    cubit = CommentsCubit(
      filterCubit: filter,
      preferenceCubit: preferenceCubit,
      blocklistCubit: blocklistCubit,
      isOfflineReading: true,
      item: Story.fromJson(const <String, dynamic>{
        'id': 100,
        'by': 'op',
        'title': 'Story',
        'kids': <int>[1],
      }),
      defaultFetchMode: FetchMode.eager,
      defaultCommentsOrder: CommentsOrder.natural,
      commentCache: CommentCache(),
      offlineRepository: _Offline(),
      hackerNewsRepository: MockHackerNewsRepository(),
      hackerNewsWebRepository: _Web(),
      collapseStateCacheRepository: _Collapse(),
      appLifecycleService: lifecycle,
    );
    cubit.emit(
      cubit.state.copyWith(
        comments: <Comment>[alive, deadByOp, deadByOther],
        status: CommentsStatus.allLoaded,
      ),
    );
  });

  tearDown(() async {
    await cubit.close();
    await locator.reset();
  });

  test('the dead filter alone lists every dead comment', () async {
    await cubit.search('', isDeadSelected: true);

    expect(cubit.state.isDeadInSearchSelected, isTrue);
    expect(matched(), <int>[deadByOp.id, deadByOther.id]);
  });

  test('the dead filter narrows a query and an author', () async {
    await cubit.search('rust');
    expect(matched(), <int>[alive.id, deadByOp.id]);

    await cubit.search('rust', isDeadSelected: true);
    expect(matched(), <int>[deadByOp.id]);

    await cubit.search('', author: 'other', isDeadSelected: true);
    expect(matched(), <int>[deadByOther.id]);
  });

  test('unselecting the dead filter restores the other results', () async {
    await cubit.search('rust', isDeadSelected: true);
    await cubit.search('rust');

    expect(cubit.state.isDeadInSearchSelected, isFalse);
    expect(matched(), <int>[alive.id, deadByOp.id]);

    await cubit.search('', isDeadSelected: true);
    await cubit.search('');
    expect(matched(), isEmpty);
  });

  test('resetting the search clears the dead filter', () async {
    await cubit.search('', isDeadSelected: true);

    cubit.resetSearch();

    expect(cubit.state.isDeadInSearchSelected, isFalse);
    expect(matched(), isEmpty);
  });

  test('the dead filter does nothing once dead comments are hidden', () async {
    showDead(enabled: false);

    await cubit.search('rust', isDeadSelected: true);
    expect(matched(), <int>[alive.id, deadByOp.id]);

    await cubit.search('', isDeadSelected: true);
    expect(matched(), isEmpty);
  });
}
