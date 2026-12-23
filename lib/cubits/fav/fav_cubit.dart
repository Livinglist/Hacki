import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';

part 'fav_state.dart';

class FavCubit extends Cubit<FavState> with Loggable {
  FavCubit({
    required AuthBloc authBloc,
    AuthRepository? authRepository,
    PreferenceRepository? preferenceRepository,
    HackerNewsRepository? hackerNewsRepository,
    HackerNewsWebRepository? hackerNewsWebRepository,
    SembastRepository? sembastRepository,
  }) : _authBloc = authBloc,
       _authRepository = authRepository ?? locator.get<AuthRepository>(),
       _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       _hackerNewsRepository =
           hackerNewsRepository ?? locator.get<HackerNewsRepository>(),
       _hackerNewsWebRepository =
           hackerNewsWebRepository ?? locator.get<HackerNewsWebRepository>(),
       _sembastRepository =
           sembastRepository ?? locator.get<SembastRepository>(),
       super(FavState.init()) {
    _authSubscription = _authBloc.stream.listen(_onAuthChanged);
    if (_authBloc.state.isLoggedIn) _onAuthChanged(_authBloc.state);
  }

  final AuthBloc _authBloc;
  final AuthRepository _authRepository;
  final PreferenceRepository _preferenceRepository;
  final HackerNewsRepository _hackerNewsRepository;
  final HackerNewsWebRepository _hackerNewsWebRepository;
  final SembastRepository _sembastRepository;
  late final StreamSubscription<AuthState> _authSubscription;
  static const int _pageSize = 100;
  String? _account;

  // A refresh supersedes an item load, but only an account change or clearing
  // favorites should invalidate an in-flight sync.
  int _session = 0;
  int _load = 0;
  bool _waitingForProfile = false;

  void _onAuthChanged(AuthState auth) {
    if (_account != auth.username) {
      _account = auth.username;
      _session++;
      emit(FavState.init());
      unawaited(_loadPage(useCache: true));
    } else if (_waitingForProfile &&
        !auth.isProfilePending &&
        !state.status.isLoading) {
      unawaited(_fetchMissingItems(_load));
    }
  }

  Future<void> _loadPage({int page = 0, bool useCache = false}) async {
    final int load = ++_load;
    emit(state.copyWith(status: Status.inProgress, currentPage: page));
    try {
      if (page == 0) {
        _waitingForProfile = false;
        final List<int> ids = await _preferenceRepository.favList(of: username);
        if (isClosed || load != _load) return;
        emit(state.copyWith(favIds: ids.toSet().toList(), favItems: <Item>[]));
      }

      // Keep saved IDs and cached items available while offline.
      if (useCache || _authBloc.state.isProfilePending) {
        final List<Item> cached = <Item>[];
        for (final int id
            in state.favIds.skip(page * _pageSize).take(_pageSize)) {
          final Item? item = await _sembastRepository.getCachedItem(id: id);
          if (isClosed || load != _load) return;
          if (item != null) cached.add(item);
        }
        _showItems(cached);
      }
    } on Exception catch (error, stackTrace) {
      if (isClosed || load != _load) return;
      logError(error, stackTrace: stackTrace);
      emit(state.copyWith(status: Status.failure));
      return;
    }

    if (_authBloc.state.isProfilePending) {
      _waitingForProfile = true;
      emit(state.copyWith(status: Status.success));
      return;
    }
    await _fetchMissingItems(load);
  }

  Future<void> _fetchMissingItems(int load) async {
    // On reconnect, fill gaps in every page opened offline.
    final int start = _waitingForProfile ? 0 : state.currentPage * _pageSize;
    _waitingForProfile = false;
    final Set<int> loaded = state.favItems.map((Item item) => item.id).toSet();
    final List<int> missing = state.favIds
        .take((state.currentPage + 1) * _pageSize)
        .skip(start)
        .where((int id) => !loaded.contains(id))
        .toList();
    try {
      if (missing.isNotEmpty) {
        emit(state.copyWith(status: Status.inProgress));
        await for (final Item item in _hackerNewsRepository.fetchItemsStream(
          ids: missing,
        )) {
          if (isClosed || load != _load) return;
          unawaited(_sembastRepository.cacheItem(item));
          _showItems(<Item>[item]);
        }
      }
    } on Exception catch (error, stackTrace) {
      logError(error, stackTrace: stackTrace);
    }
    if (!isClosed && load == _load) {
      emit(state.copyWith(status: Status.success));
    }
  }

  // Cached items and later network results share the saved order.
  void _showItems(Iterable<Item> items) {
    final Map<int, Item> byId = <int, Item>{
      for (final Item item in state.favItems) item.id: item,
      for (final Item item in items) item.id: item,
    };
    emit(
      state.copyWith(
        favItems: <Item>[
          for (final int id in state.favIds)
            if (byId.containsKey(id)) byId[id]!,
        ],
      ),
    );
  }

  Future<void> addFav(int id) async {
    if (state.favIds.contains(id)) return;

    await _preferenceRepository.addFav(username: username, id: id);

    emit(state.copyWith(favIds: List<int>.from(state.favIds)..add(id)));

    final Item? item = await _hackerNewsRepository.fetchItem(id: id);

    if (item == null) return;

    emit(
      state.copyWith(
        favItems: List<Item>.from(state.favItems)..insert(0, item),
      ),
    );

    if (_authBloc.state.isLoggedIn) {
      await _authRepository.favorite(id: id, favorite: true);
    }
  }

  void removeFav(int id) {
    _preferenceRepository
      ..removeFav(username: username, id: id)
      ..removeFav(username: '', id: id);

    emit(
      state.copyWith(
        favIds: List<int>.from(state.favIds)..remove(id),
        favItems: List<Item>.from(state.favItems)
          ..removeWhere((Item e) => e.id == id),
      ),
    );

    if (_authBloc.state.isLoggedIn) {
      _authRepository.favorite(id: id, favorite: false);
    }
  }

  void loadMore() {
    if (state.status.isLoading) return;
    unawaited(_loadPage(page: state.currentPage + 1));
  }

  void refresh() => unawaited(_loadPage());

  void removeAll() {
    _session++;
    _load++;
    _waitingForProfile = false;
    _preferenceRepository
      ..clearAllFavs(username: '')
      ..clearAllFavs(username: _authBloc.state.username);
    emit(FavState.init());
  }

  Future<void> merge({
    required AppExceptionHandler onError,
    required VoidCallback onSuccess,
  }) async {
    if (!_authBloc.state.isLoggedIn || state.mergeStatus.isLoading) return;
    final String account = username;
    final int session = _session;
    bool isCurrent() =>
        !isClosed &&
        _session == session &&
        _authBloc.state.isLoggedIn &&
        username == account;

    emit(state.copyWith(mergeStatus: Status.inProgress));
    try {
      final Iterable<int> remote = await _hackerNewsWebRepository
          .fetchFavorites(of: account);
      if (!isCurrent()) return;

      // The in-memory list can still be loading or have changed during sync.
      final List<int> saved = await _preferenceRepository.favList(of: account);
      if (!isCurrent()) return;
      await _preferenceRepository.overwriteFav(
        username: account,
        ids: <int>{...remote, ...saved},
      );
    } on Exception catch (error) {
      if (!isCurrent()) return;
      emit(state.copyWith(mergeStatus: Status.failure));
      onError(error is AppException ? error : GenericException(error: error));
      return;
    }

    if (!isCurrent()) return;
    emit(state.copyWith(mergeStatus: Status.success));
    onSuccess();
    refresh();
  }

  void switchTab() =>
      emit(state.copyWith(isDisplayingStories: !state.isDisplayingStories));

  @override
  Future<void> close() async {
    _load++;
    await _authSubscription.cancel();
    await super.close();
  }

  @override
  String get logIdentifier => 'FavCubit';
}

extension on FavCubit {
  String get username => _authBloc.state.username;
}
