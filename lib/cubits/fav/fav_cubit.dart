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

/// Favorite stories and comments for guests and signed-in users.
///
/// When no one is signed in, Hacki saves guest favorites under an empty
/// username. Signing in displays the guest and account lists together without
/// duplicates. Signing out shows only guest favorites and keeps the account's
/// saved list for the next login.
///
/// When [AuthBloc] restores a session offline, the cubit loads saved IDs and
/// cached items while the public profile is pending. Once the lookup succeeds,
/// it fetches missing items across all pages opened offline.
///
/// Signing in does not upload guest favorites to Hacker News. While signed in,
/// [addFav] and [removeFav] can update individual favorites on the website.
/// A manual [merge] imports website favorites into the account's saved list
/// and keeps favorites added during the download. Signing out or switching
/// accounts invalidates pending item loads and syncs.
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

  AuthState? _lastAuth;

  /// The version of the favorites list a website sync may update.
  ///
  /// Clearing favorites or changing accounts invalidates an earlier sync,
  /// even if the same user signs back in.
  int _favoritesVersion = 0;

  /// The latest request to load items from the cache or network.
  ///
  /// Refreshing replaces older reads without interrupting a website sync.
  int _itemRequestId = 0;

  void _onAuthChanged(AuthState auth) {
    final AuthState? previous = _lastAuth;
    _lastAuth = auth;
    if (previous == null || previous.username != auth.username) {
      _favoritesVersion++;
      emit(FavState.init());
      unawaited(_loadItems(page: 0, useCache: true));
    } else if (previous.isProfilePending &&
        !auth.isProfilePending &&
        !state.status.isLoading) {
      // A load already in progress checks readiness after reading the cache.
      unawaited(_loadItems());
    }
  }

  /// Loads [page], or fills gaps in all pages opened offline when omitted.
  ///
  /// Page zero reloads the saved IDs. Startup prefers cached items, while an
  /// explicit refresh goes to the network once the profile is available.
  Future<void> _loadItems({int? page, bool useCache = false}) async {
    final int requestId = ++_itemRequestId;
    bool isCurrent() => !isClosed && requestId == _itemRequestId;
    final bool profileWasPending = _authBloc.state.isProfilePending;
    // The profile can arrive during a cache read on a later page. Reconnects
    // and retries need to fill gaps in every page opened so far.
    final int firstPage = profileWasPending || state.status == Status.failure
        ? 0
        : page ?? 0;
    emit(state.copyWith(status: Status.inProgress, currentPage: page));
    try {
      if (page == 0) {
        final List<int> ids = await _preferenceRepository.favList(of: username);
        if (!isCurrent()) return;
        emit(state.copyWith(favIds: ids.toSet().toList(), favItems: <Item>[]));
      }

      if (page != null && (useCache || profileWasPending)) {
        final List<Item> cached = <Item>[];
        for (final int id
            in state.favIds.skip(page * _pageSize).take(_pageSize)) {
          final Item? item = await _sembastRepository.getCachedItem(id: id);
          if (!isCurrent()) return;
          if (item != null) cached.add(item);
        }
        _showItems(cached);
      }

      if (!_authBloc.state.isProfilePending) {
        await for (final Item item in _fetchMissingItems(firstPage)) {
          if (!isCurrent()) return;
          unawaited(_sembastRepository.cacheItem(item));
          _showItems(<Item>[item]);
        }
      }
      if (isCurrent()) emit(state.copyWith(status: Status.success));
    } on Exception catch (error, stackTrace) {
      if (!isCurrent()) return;
      logError(error, stackTrace: stackTrace);
      emit(state.copyWith(status: Status.failure));
    }
  }

  /// A stream of missing favorites from [firstPage] through the current page.
  ///
  /// Fetches items in saved order, skipping items in [FavState.favItems].
  /// Passing zero fills gaps across all pages opened offline. If every item
  /// is loaded, the stream is empty and no network request is made.
  Stream<Item> _fetchMissingItems(int firstPage) {
    final Set<int> loaded = state.favItems.map((Item item) => item.id).toSet();
    final List<int> missing = state.favIds
        .take((state.currentPage + 1) * _pageSize)
        .skip(firstPage * _pageSize)
        .where((int id) => !loaded.contains(id))
        .toList();
    if (missing.isEmpty) return const Stream<Item>.empty();
    return _hackerNewsRepository.fetchItemsStream(ids: missing);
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

  /// Saves [id] locally before fetching the item and updating Hacker News.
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

  /// Removes [id] from both guest and current account favorites.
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

  /// Retries a failed page before advancing to the next one.
  void loadMore() {
    if (state.status.isLoading) return;
    final int page = state.status == Status.failure
        ? state.currentPage
        : state.currentPage + 1;
    unawaited(_loadItems(page: page));
  }

  /// Reloads the first page without interrupting an ongoing [merge].
  void refresh() => unawaited(_loadItems(page: 0));

  /// Clears guest and account favorites, invalidating pending loads and syncs.
  void removeAll() {
    _favoritesVersion++;
    _itemRequestId++;
    _preferenceRepository
      ..clearAllFavs(username: '')
      ..clearAllFavs(username: _authBloc.state.username);
    emit(FavState.init());
  }

  /// Merges website favorites with the latest IDs saved on this device.
  ///
  /// Calls [onSuccess] after saving and before refreshing the list. A failed
  /// read or write calls [onError]. Discarded syncs call neither callback.
  Future<void> merge({
    required AppExceptionHandler onError,
    required VoidCallback onSuccess,
  }) async {
    if (!_authBloc.state.isLoggedIn || state.mergeStatus.isLoading) return;
    final String account = username;
    final int version = _favoritesVersion;
    bool isCurrent() =>
        !isClosed &&
        _favoritesVersion == version &&
        _authBloc.state.isLoggedIn &&
        username == account;

    emit(state.copyWith(mergeStatus: Status.inProgress));
    try {
      final Iterable<int> remote = await _hackerNewsWebRepository
          .fetchFavorites(of: account);
      if (!isCurrent()) return;

      // Read after the website responds so we keep favorites saved during
      // the request, even if the in-memory list is still empty.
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
    _itemRequestId++;
    await _authSubscription.cancel();
    await super.close();
  }

  @override
  String get logIdentifier => 'FavCubit';
}

extension on FavCubit {
  String get username => _authBloc.state.username;
}
