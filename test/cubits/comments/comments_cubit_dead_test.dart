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

/// Covers dead comment visibility and the optional use of a saved session.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferenceState preferences;
  late MockHackerNewsRepository repository;
  late CommentsCubit cubit;
  // Track cookie reads separately from thread requests to detect a login.
  late MockAuthRepository auth;
  late _Web web;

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
    repository = MockHackerNewsRepository();
    auth = MockAuthRepository();
    web = _Web();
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
      hackerNewsRepository: repository,
      hackerNewsWebRepository: web,
      authRepository: auth,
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

  setUpAll(() => registerFallbackValue(alive));

  for (final String? session in <String?>[null, 'user=me&session']) {
    test('showdead refresh only reads a saved session ($session)', () async {
      cubit.emit(cubit.state.copyWith(item: alive, isOfflineReading: false));
      when(
        () => repository.fetchItem(id: alive.id),
      ).thenAnswer((_) async => alive);
      when(auth.savedSessionCookie).thenAnswer((_) async => session);
      // Match the saved cookie exactly, including an anonymous read.
      Stream<Comment> request() =>
          web.fetchCommentsStream(any(), cookie: session);
      when(request).thenAnswer((_) => const Stream<Comment>.empty());

      await cubit.refresh(onError: null);
      await pumpEventQueue();
      verify(auth.savedSessionCookie).called(1);
      verifyNoMoreInteractions(auth);
      verify(request).called(1);
    });
  }

  group('dead comment in a separate thread', () {
    late Comment fetched;

    setUp(() {
      fetched = Comment.fromJson(const <String, dynamic>{
        'id': 2,
        'parent': 42,
        'by': 'op',
        'text': '[dead]',
        'dead': true,
        'kids': <int>[4],
      });
      when(
        () => repository.fetchItem(id: deadByOp.id),
      ).thenAnswer((_) async => fetched);
      when(
        () => repository.fetchCommentsStream(
          ids: any(named: 'ids'),
          getFromCache: any(named: 'getFromCache'),
        ),
      ).thenAnswer((_) => const Stream<Comment>.empty());
      cubit.emit(
        cubit.state.copyWith(
          item: deadByOp,
          isOfflineReading: false,
          fetchMode: FetchMode.lazy,
        ),
      );
    });

    test(
      'keeps the body and updates thread links on open and refresh',
      () async {
        await cubit.init(shouldUseCommentCacheInMemory: true);
        final BuildableComment root = cubit.state.item as BuildableComment;
        expect(root.text, deadByOp.text);
        expect(root.elements.single.text, deadByOp.text);
        expect(root.dead, isTrue);
        expect(root.parent, 42);
        expect(root.kids, <int>[4]);

        if (cubit.state.status != CommentsStatus.allLoaded) {
          await cubit.stream.firstWhere(
            (CommentsState state) => state.status == CommentsStatus.allLoaded,
          );
        }
        fetched = fetched.copyWith(kid: 5);
        await cubit.refresh(onError: null);
        expect(cubit.state.item.text, deadByOp.text);
        expect(cubit.state.item.kids, <int>[4, 5]);
      },
    );

    test('keeps the placeholder when dead comments are hidden', () async {
      showDead(enabled: false);
      await cubit.init();
      expect(cubit.state.item.text, '[dead]');
    });

    test('uses the new body if the comment is live again', () async {
      fetched = _comment(deadByOp.id, text: 'Updated body');
      await cubit.init();
      expect(cubit.state.item.dead, isFalse);
      expect(cubit.state.item.text, fetched.text);
    });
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
