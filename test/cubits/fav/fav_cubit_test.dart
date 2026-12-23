import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _MockAuthBloc extends Mock implements AuthBloc {}

class _MockWebRepository extends Mock implements HackerNewsWebRepository {}

class _Items extends MockHackerNewsRepository {
  final List<int> requested = <int>[];
  Stream<Item>? nextResponse;

  @override
  Stream<Item> fetchItemsStream({
    required List<int> ids,
    Future<Item?> Function(int)? getFromCache,
  }) async* {
    final Stream<Item>? response = nextResponse;
    if (response != null) {
      nextResponse = null;
      yield* response;
      return;
    }
    for (final int id in ids) {
      final Item? cached = await getFromCache?.call(id);
      if (cached == null) requested.add(id);
      yield cached ?? Story.fromJson(<String, dynamic>{'id': id});
    }
  }
}

void main() {
  const AuthState pending = AuthState(
    user: User.emptyWithId('alice'),
    isLoggedIn: true,
    isProfilePending: true,
    status: Status.success,
    agreedToEULA: true,
  );
  final Story cached = Story.fromJson(const <String, dynamic>{'id': 1});
  late _MockAuthBloc auth;
  late StreamController<AuthState> states;
  late MockPreferenceRepository prefs;
  late MockSembastRepository cache;
  late _Items items;
  late Completer<Iterable<int>> website;
  late FavCubit cubit;

  Future<void> changeAuth(AuthState state) async {
    when(() => auth.state).thenReturn(state);
    states.add(state);
    await pumpEventQueue();
  }

  setUpAll(() {
    registerFallbackValue(cached);
    locator.registerSingleton<Logger>(MockLogger());
  });
  tearDownAll(locator.reset);

  setUp(() async {
    auth = _MockAuthBloc();
    states = StreamController<AuthState>.broadcast();
    when(() => auth.state).thenReturn(const AuthState.init());
    when(() => auth.stream).thenAnswer((_) => states.stream);

    prefs = MockPreferenceRepository();
    when(() => prefs.favList(of: 'alice')).thenAnswer((_) async => <int>[1, 2]);
    when(() => prefs.favList(of: 'bob')).thenAnswer((_) async => <int>[]);
    when(
      () => prefs.overwriteFav(
        username: any(named: 'username'),
        ids: any(named: 'ids'),
      ),
    ).thenAnswer((_) async {});

    cache = MockSembastRepository();
    when(
      () => cache.getCachedItem(id: any(named: 'id')),
    ).thenAnswer((_) async => null);
    when(() => cache.getCachedItem(id: 1)).thenAnswer((_) async => cached);
    when(
      () => cache.cacheItem(any()),
    ).thenAnswer((_) async => <String, Object?>{});

    items = _Items();
    website = Completer<Iterable<int>>();
    final _MockWebRepository web = _MockWebRepository();
    when(
      () => web.fetchFavorites(of: 'alice'),
    ).thenAnswer((_) => website.future);
    cubit = FavCubit(
      authBloc: auth,
      authRepository: MockAuthRepository(),
      preferenceRepository: prefs,
      hackerNewsRepository: items,
      hackerNewsWebRepository: web,
      sembastRepository: cache,
    );
    await changeAuth(pending);
  });

  tearDown(() async {
    await cubit.close();
    await states.close();
  });

  test(
    'shows saved favorites offline and loads missing items on reconnect',
    () async {
      expect(cubit.state.favIds, <int>[1, 2]);
      expect(cubit.state.favItems, <Item>[cached]);
      expect(items.requested, isEmpty);

      await changeAuth(pending.copyWith(isProfilePending: false));

      expect(items.requested, <int>[2]);
      expect(cubit.state.favItems.map((Item item) => item.id), <int>[1, 2]);
    },
  );

  test('a profile arriving during a cache read triggers one fetch', () async {
    final Completer<Item?> reading = Completer<Item?>();
    when(() => cache.getCachedItem(id: 1)).thenAnswer((_) => reading.future);
    cubit.refresh();
    await pumpEventQueue();
    expect(cubit.state.status, Status.inProgress);

    await changeAuth(pending.copyWith(isProfilePending: false));
    expect(items.requested, isEmpty);
    reading.complete(cached);
    await pumpEventQueue();

    expect(items.requested, <int>[2]);
    expect(cubit.state.status, Status.success);
    expect(cubit.state.favItems.map((Item item) => item.id), <int>[1, 2]);
  });

  test('reconnect fills gaps across pages in saved order', () async {
    final List<int> ids = List<int>.generate(101, (int index) => 101 - index);
    when(() => prefs.favList(of: 'alice')).thenAnswer((_) async => ids);
    cubit.refresh();
    await pumpEventQueue();
    cubit.loadMore();
    await pumpEventQueue();

    expect(items.requested, isEmpty);
    expect(cubit.state.favItems, <Item>[cached]);
    await changeAuth(pending.copyWith(isProfilePending: false));
    expect(items.requested, ids.take(100));
    expect(cubit.state.favItems.map((Item item) => item.id), ids);
  });

  test('a failed item stream keeps previously loaded favorites', () async {
    final StreamController<Item> response = StreamController<Item>();
    items.nextResponse = response.stream;
    await changeAuth(pending.copyWith(isProfilePending: false));
    response.addError(Exception('offline'));
    await response.close();
    await pumpEventQueue();

    expect(cubit.state.status, Status.failure);
    expect(cubit.state.favIds, <int>[1, 2]);
    expect(cubit.state.favItems, <Item>[cached]);
  });

  test('retrying a failed page fetches only its missing items', () async {
    final List<int> ids = List<int>.generate(102, (int index) => index + 1);
    when(() => prefs.favList(of: 'alice')).thenAnswer((_) async => ids);
    cubit.refresh();
    await pumpEventQueue();
    await changeAuth(pending.copyWith(isProfilePending: false));
    items.requested.clear();

    final StreamController<Item> response = StreamController<Item>();
    items.nextResponse = response.stream;
    cubit.loadMore();
    response
      ..add(Story.fromJson(const <String, dynamic>{'id': 101}))
      ..addError(Exception('offline'));
    await response.close();
    await pumpEventQueue();
    expect(cubit.state.status, Status.failure);

    cubit.loadMore();
    await pumpEventQueue();
    expect(items.requested, <int>[102]);
    expect(cubit.state.status, Status.success);
    expect(cubit.state.favItems.map((Item item) => item.id), ids);
  });

  test('a late item cannot replace a newer refresh result', () async {
    final Completer<Item> delayed = Completer<Item>();
    items.nextResponse = delayed.future.asStream();
    await changeAuth(pending.copyWith(isProfilePending: false));
    expect(cubit.state.status, Status.inProgress);

    cubit.refresh();
    await pumpEventQueue();
    final FavState refreshed = cubit.state;
    expect(refreshed.status, Status.success);
    expect(refreshed.favItems.last.id, 2);

    delayed.complete(
      Story.fromJson(const <String, dynamic>{'id': 2, 'title': 'old'}),
    );
    await pumpEventQueue();
    expect(cubit.state, refreshed);
  });

  test(
    'sync includes favorites saved while the website request was pending',
    () async {
      bool synced = false;
      final Future<void> sync = cubit.merge(
        onError: (AppException e) => fail(e.toString()),
        onSuccess: () => synced = true,
      );
      cubit.refresh();
      await pumpEventQueue();
      when(
        () => prefs.favList(of: 'alice'),
      ).thenAnswer((_) async => <int>[1, 2, 3]);
      website.complete(<int>[4, 2, 4]);
      await sync;
      await pumpEventQueue();

      expect(synced, isTrue);
      expect(items.requested, isEmpty);
      expect(
        verify(
          () => prefs.overwriteFav(
            username: 'alice',
            ids: captureAny(named: 'ids'),
          ),
        ).captured.single,
        <int>[4, 2, 1, 3],
      );
    },
  );

  test(
    'an unreadable saved list is never replaced by website results',
    () async {
      when(() => prefs.favList(of: 'alice')).thenThrow(Exception('storage'));
      website.complete(<int>[4]);
      AppException? failure;
      await cubit.merge(
        onError: (AppException error) => failure = error,
        onSuccess: () =>
            fail('Reported success without reading saved favorites'),
      );

      expect(failure, isNotNull);
      expect(cubit.state.mergeStatus, Status.failure);
      verifyNever(
        () => prefs.overwriteFav(
          username: 'alice',
          ids: any(named: 'ids'),
        ),
      );
    },
  );

  test('logout during the storage read cancels the write', () async {
    final Completer<List<int>> read = Completer<List<int>>();
    when(() => prefs.favList(of: 'alice')).thenAnswer((_) => read.future);
    when(() => prefs.favList(of: '')).thenAnswer((_) async => <int>[]);
    website.complete(<int>[4]);
    final Future<void> sync = cubit.merge(
      onError: (AppException e) => fail(e.toString()),
      onSuccess: () => fail('Reported success after logout'),
    );
    await pumpEventQueue();
    await changeAuth(const AuthState.init());
    read.complete(<int>[1, 2]);
    await sync;

    verifyNever(
      () => prefs.overwriteFav(
        username: any(named: 'username'),
        ids: any(named: 'ids'),
      ),
    );
    expect(cubit.state.favIds, isEmpty);
  });

  test('discards a sync result after switching accounts', () async {
    final Future<void> sync = cubit.merge(
      onError: (AppException e) => fail(e.toString()),
      onSuccess: () => fail('Reported success after switching accounts'),
    );
    await changeAuth(pending.copyWith(user: const User.emptyWithId('bob')));
    website.complete(<int>[4]);
    await sync;

    verifyNever(
      () => prefs.overwriteFav(
        username: any(named: 'username'),
        ids: any(named: 'ids'),
      ),
    );
    expect(cubit.state.mergeStatus, isNot(Status.success));
  });

  test(
    'signing back into the same account invalidates an earlier sync',
    () async {
      when(() => prefs.favList(of: '')).thenAnswer((_) async => <int>[]);
      final Future<void> sync = cubit.merge(
        onError: (AppException e) => fail(e.toString()),
        onSuccess: () => fail('Reported success for a previous session'),
      );
      await changeAuth(const AuthState.init());
      await changeAuth(pending);
      website.complete(<int>[4]);
      await sync;

      verifyNever(
        () => prefs.overwriteFav(
          username: 'alice',
          ids: any(named: 'ids'),
        ),
      );
      expect(cubit.state.mergeStatus, Status.idle);
    },
  );
}
