import 'dart:async';
import 'dart:collection';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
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

class _CountingBlocklist extends ListBase<String> {
  final List<String> _values = <String>[];
  int containsCalls = 0;

  @override
  int get length => _values.length;

  @override
  set length(int value) => _values.length = value;

  @override
  String operator [](int index) => _values[index];

  @override
  void operator []=(int index, String value) => _values[index] = value;

  @override
  bool contains(Object? element) {
    containsCalls++;
    return _values.contains(element);
  }
}

typedef _Request = ({
  int id,
  String source,
  String target,
  Completer<String> response,
});

class _TranslationService implements TranslationService {
  final List<_Request> requests = <_Request>[];
  bool available = true;
  bool completeAutomatically = false;
  int availabilityRequests = 0;
  Future<bool>? availability;

  @override
  Future<bool> isAvailable() {
    availabilityRequests++;
    return availability ?? Future<bool>.value(available);
  }

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) {
    final Completer<String> response = Completer<String>();
    requests.add((
      id: commentId,
      source: text,
      target: targetLanguage,
      response: response,
    ));
    if (completeAutomatically) response.complete('Translated $commentId');
    return response.future;
  }
}

Comment _comment(
  int id, {
  String? text,
  String author = 'author',
  int parent = 100,
  int level = 0,
  List<int> kids = const <int>[],
  bool hidden = false,
  bool dead = false,
  bool deleted = false,
  bool collapsed = false,
  bool hiddenByUser = false,
}) =>
    Comment.fromJson(<String, dynamic>{
      'id': id,
      'parent': parent,
      'by': author,
      'text': text ?? 'Comment $id',
      'kids': kids,
      'hidden': hidden,
      'dead': dead,
      'deleted': deleted,
    }).copyWith(
      level: level,
      isCollapsedByUser: collapsed,
      isHiddenByUser: hiddenByUser,
    );

Story _story({int id = 100, String text = ''}) =>
    Story.fromJson(<String, dynamic>{
      'id': id,
      'title': 'Story',
      'text': text,
      'kids': const <int>[1],
    });

Future<void> _waitFor(bool Function() condition) async {
  final Stopwatch stopwatch = Stopwatch()..start();
  while (!condition()) {
    if (stopwatch.elapsed > const Duration(seconds: 5)) {
      fail('Condition was not met in time.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();

  late _TranslationService service;
  late TranslationCubit translation;
  late _Preferences preferenceCubit;
  late PreferenceState preferences;
  late StreamController<PreferenceState> preferenceChanges;
  late _Blocklist blocklistCubit;
  late BlocklistState blocklist;
  late StreamController<BlocklistState> blocklistChanges;
  late StreamController<AppLifecycleState> lifecycle;
  late _Offline offline;
  late MockHackerNewsRepository repository;
  late List<CommentsCubit> cubits;

  CommentsCubit build({
    Item? item,
    FetchMode mode = FetchMode.eager,
    bool offlineReading = true,
  }) {
    final _Filter filter = _Filter();
    when(() => filter.state).thenReturn(FilterState.init());
    final _Lifecycle appLifecycle = _Lifecycle();
    when(() => appLifecycle.stream).thenAnswer((_) => lifecycle.stream);
    final CommentsCubit cubit = CommentsCubit(
      filterCubit: filter,
      preferenceCubit: preferenceCubit,
      translationCubit: translation,
      blocklistCubit: blocklistCubit,
      isOfflineReading: offlineReading,
      item: item ?? _story(),
      defaultFetchMode: mode,
      defaultCommentsOrder: CommentsOrder.natural,
      commentCache: CommentCache(),
      offlineRepository: offline,
      hackerNewsRepository: repository,
      hackerNewsWebRepository: _Web(),
      collapseStateCacheRepository: _Collapse(),
      appLifecycleService: appLifecycle,
    );
    cubits.add(cubit);
    return cubit;
  }

  void load(CommentsCubit cubit, List<Comment> comments) {
    cubit.emit(
      cubit.state.copyWith(
        comments: comments,
        status: CommentsStatus.allLoaded,
      ),
    );
  }

  void setLanguage(String language) {
    preferences = preferences.copyWithPreference(
      TranslationLanguagePreference(val: language),
    );
    preferenceChanges.add(preferences);
  }

  void setAutomatic(bool automatic) {
    preferences = preferences.copyWithPreference(
      ShowTranslationsAutomaticallyPreference(val: automatic),
    );
    preferenceChanges.add(preferences);
  }

  Future<void> search(
    CommentsCubit cubit,
    String query, {
    String author = '',
  }) async {
    await cubit.search(query, author: author);
    await _waitFor(() => cubit.state.inThreadSearchStatus == Status.success);
  }

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    cubits = <CommentsCubit>[];
    service = _TranslationService();
    translation = TranslationCubit(service: service);
    preferences = PreferenceState.init()
        .copyWithPreference(const TranslationLanguagePreference(val: 'es'))
        .copyWithPreference(
          const PreserveCollapseStateAfterScreenExit(val: false),
        )
        .copyWithPreference(
          const PersistCollapseStateAcrossSessions(val: false),
        )
        .copyWith(status: Status.success);
    preferenceChanges = StreamController<PreferenceState>.broadcast();
    preferenceCubit = _Preferences();
    when(() => preferenceCubit.state).thenAnswer((_) => preferences);
    when(
      () => preferenceCubit.stream,
    ).thenAnswer((_) => preferenceChanges.stream);
    blocklist = const BlocklistState(blocklist: <String>[]);
    blocklistChanges = StreamController<BlocklistState>.broadcast();
    blocklistCubit = _Blocklist();
    when(() => blocklistCubit.state).thenAnswer((_) => blocklist);
    when(
      () => blocklistCubit.stream,
    ).thenAnswer((_) => blocklistChanges.stream);
    lifecycle = StreamController<AppLifecycleState>.broadcast();
    offline = _Offline();
    repository = MockHackerNewsRepository();
  });

  tearDown(() async {
    for (final CommentsCubit cubit in cubits) {
      if (!cubit.isClosed) await cubit.close();
    }
    for (final _Request request in service.requests) {
      if (!request.response.isCompleted) {
        request.response.complete('Translated');
      }
    }
    await translation.close();
    await preferenceChanges.close();
    await blocklistChanges.close();
    await lifecycle.close();
    await locator.reset();
  });

  test(
    'Time Machine queues cached-only ancestors in the owning controller',
    () async {
      service.completeAutomatically = true;
      final Comment ancestor = _comment(22001);
      final Comment selected = _comment(22002, parent: ancestor.id);
      CommentCache().cacheComment(ancestor);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[selected]);
      await _waitFor(() => translation.state.translations.length == 1);

      cubit.prepareTimeMachineTranslations(selected);
      await _waitFor(() => translation.state.translations.length == 2);
      expect(service.requests.map((_Request request) => request.id), <int>[
        selected.id,
        ancestor.id,
      ]);
      expect(cubit.state.comments, <Comment>[selected]);

      translation
        ..toggle()
        ..toggle();
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      setLanguage('fr');
      await _waitFor(() => service.requests.length == 4);
      await _waitFor(() => translation.state.pendingCount == 0);
      expect(
        service.requests.skip(2).map((_Request request) => request.id).toSet(),
        <int>{selected.id, ancestor.id},
      );

      cubit.clearTimeMachineTranslations();
      setLanguage('de');
      await _waitFor(() => service.requests.length == 5);
      expect(service.requests.last.id, selected.id);
    },
  );

  test(
    'closing Time Machine discards its queued cached-only ancestors',
    () async {
      final Comment ancestor = _comment(22011);
      final Comment selected = _comment(22012, parent: ancestor.id);
      CommentCache().cacheComment(ancestor);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(22013), selected]);
      await _waitFor(() => service.requests.length == 2);

      cubit
        ..prepareTimeMachineTranslations(selected)
        ..clearTimeMachineTranslations();
      service.requests[0].response.complete('First');
      service.requests[1].response.complete('Selected');
      await _waitFor(() => translation.state.pendingCount == 0);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      expect(
        service.requests.any((_Request request) => request.id == ancestor.id),
        isFalse,
      );
    },
  );

  test(
    'Time Machine keeps the loaded canonical version over older cache text',
    () async {
      service.completeAutomatically = true;
      final Comment oldAncestor = _comment(22021, text: 'Old ancestor');
      CommentCache().cacheComment(oldAncestor);
      final Comment currentAncestor = _comment(22021, text: 'Edited ancestor');
      final Comment selected = _comment(22022, parent: oldAncestor.id);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[currentAncestor, selected]);
      await _waitFor(() => translation.state.translations.length == 2);

      cubit.prepareTimeMachineTranslations(selected);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      expect(
        translation.state.translationFor(
          commentId: currentAncestor.id,
          source: currentAncestor.text,
        ),
        isNotNull,
      );
      expect(
        service.requests.any(
          (_Request request) => request.source == 'Old ancestor',
        ),
        isFalse,
      );
    },
  );

  test(
    'Time Machine cannot register stale replies after a root change',
    () async {
      service.completeAutomatically = true;
      final Comment previousReply = _comment(22023);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[previousReply]);
      await _waitFor(() => translation.state.translations.length == 1);
      cubit
        ..emit(cubit.state.copyWith(item: _story(id: 200)))
        ..prepareTimeMachineTranslations(previousReply);
      setLanguage('fr');
      await _waitFor(() => translation.state.targetLanguage == 'fr');
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(1));
    },
  );

  test(
    'in-thread matches reuse canonical loaded comment translations',
    () async {
      service.completeAutomatically = true;
      final Comment selected = _comment(22031, text: 'Needle in original text');
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[selected, _comment(22032)]);
      await _waitFor(() => translation.state.translations.length == 2);

      await search(cubit, 'Translated ${selected.id}');
      expect(cubit.state.matchedComments.single.text, selected.text);
      expect(cubit.state.matchedComments.single, same(selected));
      expect(service.requests, hasLength(2));
      expect(
        translation.state.translationFor(
          commentId: selected.id,
          source: cubit.state.matchedComments.single.text,
        ),
        isNotNull,
      );
    },
  );

  test(
    'search falls back while pending then matches displayed translation only',
    () async {
      final Comment original = _comment(
        330001,
        text: 'An English needle in the original body',
      );
      CommentCache().cacheComment(original);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[original]);
      await _waitFor(() => service.requests.length == 1);

      await search(cubit, 'English needle');
      expect(cubit.state.matchedComments.single, same(original));
      await search(cubit, 'AGUJA');
      expect(cubit.state.matchedComments, isEmpty);

      service.requests.single.response.complete('Una aguja en el texto');
      await _waitFor(() => cubit.state.matchedComments.isNotEmpty);
      expect(cubit.state.inThreadSearchQuery, 'AGUJA');
      expect(cubit.state.matchedComments.single, same(original));
      await search(cubit, 'English needle');
      expect(cubit.state.matchedComments, isEmpty);
      expect(cubit.state.comments.single, same(original));
      expect(CommentCache().getComment(original.id)?.text, original.text);
      expect(
        translation.state.translationFor(
          commentId: original.id,
          source: original.text,
        ),
        'Una aguja en el texto',
      );
      expect(service.requests, hasLength(1));
    },
  );

  test(
    'translated search retains author matching and author filters',
    () async {
      final Comment alice = _comment(
        330011,
        author: 'Alice',
        text: 'First English body',
      );
      final Comment bob = _comment(
        330012,
        author: 'Bob',
        text: 'Second English body',
      );
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[alice, bob]);
      await _waitFor(() => service.requests.length == 2);
      service.requests[0].response.complete('Texto compartido uno');
      service.requests[1].response.complete('Texto compartido dos');
      await _waitFor(() => translation.state.translations.length == 2);

      await search(cubit, 'COMPARTIDO', author: 'Alice');
      expect(cubit.state.matchedComments, <Comment>[alice]);
      await search(cubit, '', author: 'Bob');
      expect(cubit.state.matchedComments, <Comment>[bob]);
      await search(cubit, 'alice');
      expect(cubit.state.matchedComments, <Comment>[alice]);
      await search(cubit, 'English', author: 'Alice');
      expect(cubit.state.matchedComments, isEmpty);
      expect(cubit.state.comments, <Comment>[alice, bob]);
      expect(service.requests, hasLength(2));
    },
  );

  test(
    'open search follows streamed replies and edits as translations arrive',
    () async {
      final StreamController<Comment> incoming = StreamController<Comment>();
      when(
        () => offline.getCachedCommentsStream(ids: any(named: 'ids')),
      ).thenAnswer((_) => incoming.stream);
      final CommentsCubit cubit = build();
      await cubit.init();
      await search(cubit, 'piano');
      incoming.add(_comment(330013, text: 'A piano'));
      await incoming.close();
      await _waitFor(() => service.requests.length == 1);
      expect(cubit.state.matchedComments.single.text, 'A piano');
      service.requests.single.response.complete('Un piano');
      await _waitFor(() => translation.state.translations.isNotEmpty);

      await cubit.updateCommentText(id: 330013, text: 'An instrument');
      expect(cubit.state.matchedComments, isEmpty);
      await _waitFor(() => service.requests.length == 2);
      service.requests.last.response.complete('Un piano de cola');
      await _waitFor(() => cubit.state.matchedComments.isNotEmpty);
      expect(cubit.state.matchedComments.single.text, 'An instrument');
      expect(service.requests, hasLength(2));
    },
  );

  test(
    'matches stay in thread order and refresh on reopening search',
    () async {
      final Comment first = _comment(330015, text: 'First reply');
      final Comment second = _comment(330016, text: 'Second reply');
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[first, second]);
      await _waitFor(() => service.requests.length == 2);
      await search(cubit, 'respuesta');
      service.requests.last.response.complete('Segunda respuesta');
      await _waitFor(() => cubit.state.matchedComments.length == 1);
      expect(cubit.state.matchedComments.single, same(second));
      service.requests.first.response.complete('Primera respuesta');
      await _waitFor(() => cubit.state.matchedComments.length == 2);
      expect(cubit.state.matchedComments, <Comment>[first, second]);

      cubit.setInThreadSearchActive(false);
      translation.toggle();
      await pumpEventQueue();
      cubit.setInThreadSearchActive(true);
      expect(cubit.state.inThreadSearchQuery, 'respuesta');
      expect(cubit.state.matchedComments, isEmpty);
      expect(service.requests, hasLength(2));
    },
  );

  test('active query follows hide, show and target language changes', () async {
    final Comment original = _comment(330021, text: 'Original forest');
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[original]);
    await _waitFor(() => service.requests.length == 1);
    service.requests.single.response.complete('Bosque traducido');
    await _waitFor(() => translation.state.translations.isNotEmpty);
    await search(cubit, 'Bosque');
    expect(cubit.state.matchedComments, <Comment>[original]);

    translation.toggle();
    await _waitFor(() => cubit.state.matchedComments.isEmpty);
    expect(cubit.state.inThreadSearchQuery, 'Bosque');
    await search(cubit, 'Original');
    expect(cubit.state.matchedComments, <Comment>[original]);
    translation.toggle();
    await _waitFor(() => cubit.state.matchedComments.isEmpty);
    await search(cubit, 'Bosque');
    expect(cubit.state.matchedComments, <Comment>[original]);
    expect(service.requests, hasLength(1));

    setLanguage('fr');
    await _waitFor(() => service.requests.length == 2);
    await _waitFor(() => cubit.state.matchedComments.isEmpty);
    expect(cubit.state.inThreadSearchQuery, 'Bosque');
    await search(cubit, 'Original');
    expect(cubit.state.matchedComments, <Comment>[original]);
    await search(cubit, 'Forêt');
    expect(cubit.state.matchedComments, isEmpty);
    service.requests.last.response.complete('Forêt traduite');
    await _waitFor(() => cubit.state.matchedComments.isNotEmpty);
    expect(cubit.state.matchedComments.single, same(original));

    setLanguage('es');
    await _waitFor(() => translation.state.targetLanguage == 'es');
    await _waitFor(() => cubit.state.matchedComments.isEmpty);
    expect(cubit.state.inThreadSearchQuery, 'Forêt');
    await search(cubit, 'Bosque');
    expect(cubit.state.matchedComments, <Comment>[original]);
    expect(cubit.state.comments.single.text, 'Original forest');
    expect(service.requests, hasLength(2));
  });

  test(
    'streamed candidates stay linear and collapse skips lookup work',
    () async {
      const int count = 2000;
      const int rootId = count + 100;
      final _CountingBlocklist measured = _CountingBlocklist();
      blocklist = BlocklistState(blocklist: measured);
      service.completeAutomatically = true;
      final StreamController<Comment> incoming = StreamController<Comment>();
      when(
        () => offline.getCachedCommentsStream(ids: any(named: 'ids')),
      ).thenAnswer((_) => incoming.stream);
      final CommentsCubit cubit = build(item: _story(id: rootId));
      await cubit.init();
      await _waitFor(() => translation.state.available);
      measured.containsCalls = 0;
      final Future<CommentsState> loaded = cubit.stream.firstWhere(
        (CommentsState state) =>
            state.comments.length == count &&
            state.status == CommentsStatus.allLoaded,
      );
      for (int id = 1; id <= count; id++) {
        incoming.add(
          _comment(id, parent: id == 1 ? rootId : 1, level: id == 1 ? 0 : 1),
        );
      }
      await incoming.close();
      await loaded;
      await _waitFor(() => translation.state.translations.length == count);
      expect(service.requests, hasLength(count));
      expect(
        service.requests.map((_Request request) => request.id).toSet(),
        Set<int>.from(List<int>.generate(count, (int index) => index + 1)),
      );
      // Blocklist membership is checked by translation eligibility. A linear
      // bound catches repeated whole-thread candidate sweeps without timing
      // the existing list copying, parsing, or native translation work.
      expect(measured.containsCalls, lessThanOrEqualTo(count * 8));

      measured.containsCalls = 0;
      cubit.collapse(cubit.state.comments.first);
      cubit.uncollapse(cubit.state.comments.first);
      expect(measured.containsCalls, 0);
      expect(service.requests, hasLength(count));
      cubit.emit(cubit.state.copyWith(item: _story(id: rootId)));
      expect(measured.containsCalls, 0);

      await cubit.updateCommentText(id: count, text: 'Edited comment');
      await _waitFor(
        () =>
            translation.state.translationFor(
              commentId: count,
              source: 'Edited comment',
            ) !=
            null,
      );
      expect(service.requests, hasLength(count + 1));
      expect(service.requests.last.source, 'Edited comment');
      expect(measured.containsCalls, lessThanOrEqualTo(8));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'an edited empty comment is removed from queued translation work',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      await cubit.updateCommentText(id: 3, text: '');
      service.requests[0].response.complete('One');
      service.requests[1].response.complete('Two');
      await _waitFor(() => translation.state.pendingCount == 0);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
    },
  );

  test(
    'bulk replacement removes replies that were waiting in the queue',
    () async {
      final CommentsCubit cubit = build();
      final Comment first = _comment(1);
      load(cubit, <Comment>[first, _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      load(cubit, <Comment>[first]);
      service.requests[0].response.complete('One');
      service.requests[1].response.complete('Two');
      await _waitFor(() => translation.state.pendingCount == 0);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
    },
  );

  test('row updates cannot restore replies from the previous root', () async {
    service.completeAutomatically = true;
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1), _comment(2)]);
    await _waitFor(() => translation.state.translations.length == 2);
    cubit.emit(cubit.state.copyWith(item: _story(id: 200)));
    cubit.collapse(cubit.state.comments.first);
    cubit.uncollapse(cubit.state.comments.first);
    await cubit.updateCommentText(id: 2, text: 'Edited previous-root reply');
    setLanguage('fr');
    await _waitFor(() => translation.state.targetLanguage == 'fr');
    await Future<void>.delayed(Duration.zero);
    expect(service.requests, hasLength(2));
  });

  test(
    'manual entry waits for the complete saved preference snapshot',
    () async {
      preferences = preferences
          .copyWith(status: Status.inProgress)
          .copyWithPreference(const TranslationLanguagePreference());
      final CommentsCubit cubit = build(item: _comment(100));
      load(cubit, <Comment>[_comment(1)]);
      await Future<void>.delayed(Duration.zero);
      expect(service.availabilityRequests, 0);
      expect(translation.state.configured, isFalse);
      setAutomatic(false);
      setLanguage('es');
      await Future<void>.delayed(Duration.zero);
      expect(service.availabilityRequests, 0);
      expect(service.requests, isEmpty);
      preferences = preferences.copyWith(status: Status.success);
      preferenceChanges.add(preferences);
      await _waitFor(() => translation.state.available);
      expect(translation.state.targetLanguage, 'es');
      expect(translation.state.enabled, isFalse);
      expect(service.requests, isEmpty);
      translation.toggle();
      await _waitFor(() => service.requests.length == 2);
      expect(service.requests.map((_Request request) => request.id), <int>[
        100,
        1,
      ]);
    },
  );

  test(
    'availability and later Auto changes cannot bypass manual entry',
    () async {
      final Completer<bool> availability = Completer<bool>();
      service.availability = availability.future;
      preferences = preferences.copyWithPreference(
        const ShowTranslationsAutomaticallyPreference(val: false),
      );
      build(item: _comment(100));
      setLanguage('fr');
      setAutomatic(true);
      await Future<void>.delayed(Duration.zero);
      availability.complete(true);
      await _waitFor(() => translation.state.available);
      expect(translation.state.targetLanguage, 'fr');
      expect(translation.state.enabled, isFalse);
      expect(service.requests, isEmpty);
      translation.toggle();
      await _waitFor(() => service.requests.length == 1);
      expect(service.requests.single.target, 'fr');
    },
  );

  test(
    'reentry reapplies the saved Auto default without changing open choices',
    () async {
      preferences = preferences.copyWithPreference(
        const ShowTranslationsAutomaticallyPreference(val: false),
      );
      final CommentsCubit first = build(item: _comment(100));
      await _waitFor(() => translation.state.available);
      expect(translation.state.enabled, isFalse);
      translation.toggle();
      await _waitFor(() => service.requests.length == 1);
      service.requests.single.response.complete('Uno');
      await _waitFor(() => translation.state.pendingCount == 0);
      await first.close();
      await translation.close();
      translation = TranslationCubit(service: service);
      final CommentsCubit second = build(item: _comment(100));
      await _waitFor(() => translation.state.available);
      expect(translation.state.enabled, isFalse);
      expect(service.requests, hasLength(1));

      // Restoring this default affects the next entry, not the current display.
      setAutomatic(true);
      setLanguage('');
      setLanguage('es');
      await Future<void>.delayed(Duration.zero);
      expect(translation.state.enabled, isFalse);
      expect(service.requests, hasLength(1));
      await second.close();
      await translation.close();
      translation = TranslationCubit(service: service);
      build(item: _comment(100));
      await _waitFor(() => service.requests.length == 2);
      expect(translation.state.enabled, isTrue);
    },
  );

  test(
    'resume and new loaded comments preserve manual hidden display',
    () async {
      preferences = preferences.copyWithPreference(
        const ShowTranslationsAutomaticallyPreference(val: false),
      );
      final CommentsCubit cubit = build(item: _comment(100));
      load(cubit, <Comment>[_comment(1)]);
      await _waitFor(() => translation.state.available);
      lifecycle
        ..add(AppLifecycleState.paused)
        ..add(AppLifecycleState.resumed);
      load(cubit, <Comment>[_comment(1), _comment(2)]);
      setLanguage('fr');
      await Future<void>.delayed(Duration.zero);
      expect(translation.state.enabled, isFalse);
      expect(translation.state.targetLanguage, 'fr');
      expect(service.requests, isEmpty);
      translation.toggle();
      await _waitFor(() => service.requests.length == 2);
      expect(
        service.requests.every((_Request request) => request.target == 'fr'),
        isTrue,
      );
    },
  );

  test(
    'root and streamed replies translate without building any widgets',
    () async {
      final StreamController<Comment> comments = StreamController<Comment>();
      when(
        () => offline.getCachedCommentsStream(ids: any(named: 'ids')),
      ).thenAnswer((_) => comments.stream);
      final CommentsCubit cubit = build(item: _comment(100, kids: <int>[1]));
      await cubit.init();
      await _waitFor(() => service.requests.length == 1);
      expect(service.requests.single.id, 100);
      expect(service.requests.single.target, 'es');
      comments.add(_comment(1));
      await _waitFor(() => service.requests.length == 2);
      expect(service.requests.last.id, 1);
      await comments.close();
    },
  );

  test(
    'lazy replies and comment edits trigger translation headlessly',
    () async {
      final StreamController<Comment> replies = StreamController<Comment>();
      when(
        () => repository.fetchCommentsStream(ids: any(named: 'ids')),
      ).thenAnswer((_) => replies.stream);
      final CommentsCubit cubit = build(mode: FetchMode.lazy);
      final Comment parent = _comment(1, kids: <int>[2]);
      load(cubit, <Comment>[parent]);
      await _waitFor(() => service.requests.length == 1);
      service.requests.first.response.complete('Uno');
      cubit.loadMore(comment: parent);
      replies.add(_comment(2, parent: 1));
      await _waitFor(() => service.requests.length == 2);
      expect(service.requests.last.id, 2);
      service.requests.last.response.complete('Dos');
      await cubit.updateCommentText(id: 2, text: 'Edited reply');
      await _waitFor(() => service.requests.length == 3);
      expect(service.requests.last.source, 'Edited reply');
      await replies.close();
    },
  );

  test('root story text shares the two-request queue with replies', () async {
    const String body = 'An Ask HN story body.';
    final CommentsCubit cubit = build(item: _story(text: body));
    load(cubit, <Comment>[_comment(1), _comment(2)]);
    await _waitFor(() => service.requests.length == 2);
    expect(service.requests.first.id, 100);
    expect(service.requests.first.source, body);
    expect(service.requests.last.id, 1);
    service.requests.first.response.complete('Translated story body');
    await _waitFor(() => service.requests.length == 3);
    expect(service.requests.last.id, 2);
  });

  test(
    'manual show translates uncached story text and reuses its result',
    () async {
      const String body = 'A story body shown only after the action.';
      preferences = preferences.copyWithPreference(
        const ShowTranslationsAutomaticallyPreference(val: false),
      );
      final CommentsCubit cubit = build(item: _story(text: body));
      load(cubit, <Comment>[_comment(1)]);
      await _waitFor(() => translation.state.available);
      expect(service.requests, isEmpty);
      translation.toggle();
      await _waitFor(() => service.requests.length == 2);
      expect(service.requests.first.id, 100);
      expect(service.requests.first.source, body);
      service.requests.first.response.complete('Translated story body');
      service.requests.last.response.complete('Translated reply');
      await _waitFor(() => translation.state.pendingCount == 0);
      translation
        ..toggle()
        ..toggle();
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      expect(
        translation.state.translationFor(commentId: 100, source: body),
        'Translated story body',
      );
    },
  );

  test('a fetched story body translates before lazy replies finish', () async {
    const String body = 'A story fetched after opening the thread.';
    final StreamController<Comment> replies = StreamController<Comment>();
    when(
      () => repository.fetchItem(id: 100),
    ).thenAnswer((_) async => _story(text: body));
    when(
      () => repository.fetchCommentsStream(
        ids: any(named: 'ids'),
        getFromCache: any(named: 'getFromCache'),
      ),
    ).thenAnswer((_) => replies.stream);
    final CommentsCubit cubit = build(
      mode: FetchMode.lazy,
      offlineReading: false,
    );
    await cubit.init();
    expect(cubit.state.item.text, body);
    await _waitFor(() => service.requests.isNotEmpty);
    expect(service.requests.single.source, body);
    await replies.close();
  });

  test('refresh translates edits even with the same reply count', () async {
    when(
      () => repository.fetchItem(id: 100),
    ).thenAnswer((_) async => _story(text: 'Refreshed story body.'));
    final CommentsCubit cubit = build(
      item: _story(text: 'Original story body.'),
      mode: FetchMode.lazy,
      offlineReading: false,
    );
    await _waitFor(() => service.requests.length == 1);
    service.requests.first.response.complete('Original translation');
    await _waitFor(() => translation.state.pendingCount == 0);
    await cubit.refresh(onError: null);
    await _waitFor(() => service.requests.length == 2);
    expect(cubit.state.item.text, 'Refreshed story body.');
    expect(service.requests.last.id, 100);
    expect(service.requests.last.source, 'Refreshed story body.');
  });

  test('a title-only root story never requests title translation', () async {
    final CommentsCubit cubit = build(item: _story());
    await _waitFor(() => translation.state.available);
    expect(service.requests, isEmpty);
    load(cubit, <Comment>[_comment(1)]);
    await _waitFor(() => service.requests.length == 1);
    expect(service.requests.single.id, 1);
    expect(service.requests.single.source, 'Comment 1');
  });

  test('editing the root comment triggers a fresh translation', () async {
    final CommentsCubit cubit = build(item: _comment(100));
    await _waitFor(() => service.requests.length == 1);
    service.requests.single.response.complete('Original translation');
    await cubit.updateCommentText(id: 100, text: 'Edited root');
    await _waitFor(() => service.requests.length == 2);
    expect(cubit.state.item.text, 'Edited root');
    expect(service.requests.last.source, 'Edited root');
  });

  test('refreshing a root comment translates its updated source', () async {
    when(
      () => repository.fetchItem(id: 100),
    ).thenAnswer((_) async => _comment(100, text: 'Refreshed root'));
    when(
      () => repository.fetchCommentsStream(ids: any(named: 'ids')),
    ).thenAnswer((_) => const Stream<Comment>.empty());
    final CommentsCubit cubit = build(
      item: _comment(100),
      mode: FetchMode.lazy,
      offlineReading: false,
    );
    await _waitFor(() => service.requests.length == 1);
    service.requests.first.response.complete('Original translation');
    await cubit.refresh(onError: null);
    await _waitFor(() => service.requests.length == 2);
    expect(cubit.state.item.text, 'Refreshed root');
    expect(service.requests.last.source, 'Refreshed root');
  });

  test('dispatch is limited to two and hiding stops queued work', () async {
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[for (int id = 1; id <= 5; id++) _comment(id)]);
    await _waitFor(() => service.requests.length == 2);
    translation.toggle();
    service.requests[0].response.complete('One');
    service.requests[1].response.complete('Two');
    await Future<void>.delayed(Duration.zero);
    expect(service.requests, hasLength(2));
    expect(translation.state.enabled, isFalse);
    translation.toggle();
    await _waitFor(() => service.requests.length == 4);
    expect(service.requests.skip(2).map((_Request r) => r.id), <int>[1, 2]);
  });

  test(
    'background interruptions retry automatically without an error',
    () async {
      final List<String?> errors = <String?>[];
      final StreamSubscription<TranslationState> subscription = translation
          .stream
          .where((TranslationState state) => state.error != null)
          .listen((TranslationState state) => errors.add(state.error));
      addTearDown(subscription.cancel);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      service.requests[0].response.complete('One');
      await _waitFor(() => service.requests.length == 3);
      lifecycle
        ..add(AppLifecycleState.inactive)
        ..add(AppLifecycleState.hidden)
        ..add(AppLifecycleState.paused);
      await _waitFor(() => translation.state.pendingCount == 0);
      service.requests[1].response.completeError(
        PlatformException(code: 'CANCELLED'),
      );
      service.requests[2].response.completeError(
        PlatformException(code: 'UNAVAILABLE'),
      );
      load(cubit, <Comment>[...cubit.state.comments, _comment(4)]);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(3));
      expect(errors, isEmpty);
      lifecycle.add(AppLifecycleState.resumed);
      await _waitFor(() => service.requests.length == 5);
      expect(service.requests.skip(3).map((_Request r) => r.id), <int>[2, 3]);
      expect(
        translation.state.translationFor(commentId: 1, source: 'Comment 1'),
        'One',
      );
      service.requests[3].response.complete('Two');
      service.requests[4].response.complete('Three');
      await _waitFor(() => service.requests.length == 6);
      expect(service.requests.last.id, 4);
      service.requests.last.response.complete('Four');
      await _waitFor(() => translation.state.pendingCount == 0);
      expect(errors, isEmpty);
    },
  );

  test('late cancellation after resume cannot fail the new request', () async {
    final List<String?> errors = <String?>[];
    final StreamSubscription<TranslationState> subscription = translation.stream
        .where((TranslationState state) => state.error != null)
        .listen((TranslationState state) => errors.add(state.error));
    addTearDown(subscription.cancel);
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1)]);
    await _waitFor(() => service.requests.length == 1);
    lifecycle.add(AppLifecycleState.paused);
    await _waitFor(() => translation.state.pendingCount == 0);
    lifecycle.add(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(service.requests, hasLength(1));
    service.requests.single.response.completeError(
      PlatformException(code: 'TRANSLATION_FAILED'),
    );
    await _waitFor(() => service.requests.length == 2);
    expect(errors, isEmpty);
    expect(translation.state.failures, isEmpty);
    service.requests.last.response.complete('One');
    await _waitFor(
      () =>
          translation.state.translationFor(commentId: 1, source: 'Comment 1') ==
          'One',
    );
    expect(errors, isEmpty);
  });

  test('resume retries failures from before backgrounding', () async {
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1)]);
    await _waitFor(() => service.requests.length == 1);
    service.requests.single.response.completeError(StateError('Offline'));
    await _waitFor(() => translation.state.error != null);
    lifecycle.add(AppLifecycleState.paused);
    await _waitFor(() => translation.state.error == null);
    lifecycle.add(AppLifecycleState.resumed);
    await _waitFor(() => service.requests.length == 2);
    expect(translation.state.failures, isEmpty);
  });

  test(
    'inactive permission flow preserves active results and failures',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      lifecycle.add(AppLifecycleState.inactive);
      await Future<void>.delayed(Duration.zero);
      service.requests[0].response.complete('One');
      service.requests[1].response.completeError(StateError('Model denied'));
      await _waitFor(() => translation.state.pendingCount == 0);
      expect(service.requests, hasLength(2));
      expect(
        translation.state.translationFor(commentId: 1, source: 'Comment 1'),
        'One',
      );
      expect(
        translation.state.hasFailed(commentId: 2, source: 'Comment 2'),
        isTrue,
      );
      lifecycle.add(AppLifecycleState.resumed);
      await _waitFor(() => service.requests.length == 3);
      expect(service.requests.last.id, 3);
      service.requests.last.response.complete('Three');
      await _waitFor(() => translation.state.pendingCount == 0);
      lifecycle.add(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(3));
      expect(
        translation.state.hasFailed(commentId: 2, source: 'Comment 2'),
        isTrue,
      );
    },
  );

  for (final bool settingsOff in <bool>[false, true]) {
    test(
      'resume preserves translation ${settingsOff ? 'Off' : 'hidden'}',
      () async {
        final CommentsCubit cubit = build();
        load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
        await _waitFor(() => service.requests.length == 2);
        lifecycle.add(AppLifecycleState.paused);
        await _waitFor(() => translation.state.pendingCount == 0);
        if (settingsOff) {
          setLanguage('');
          await _waitFor(() => !translation.state.configured);
        } else {
          translation.toggle();
        }
        service.requests[0].response.completeError(
          PlatformException(code: 'CANCELLED'),
        );
        service.requests[1].response.completeError(
          PlatformException(code: 'CANCELLED'),
        );
        lifecycle.add(AppLifecycleState.resumed);
        await Future<void>.delayed(Duration.zero);
        expect(service.requests, hasLength(2));
        expect(translation.state.enabled, isFalse);
        expect(translation.state.error, isNull);
      },
    );
  }

  test('a screen opened in the background waits for resume', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1)]);
    await _waitFor(() => translation.state.available);
    expect(service.requests, isEmpty);
    lifecycle.add(AppLifecycleState.resumed);
    await _waitFor(() => service.requests.length == 1);
  });

  test(
    'lifecycle events during close leave the translation owner intact',
    () async {
      final Completer<void> cancellation = Completer<void>();
      final StreamController<Comment> incoming = StreamController<Comment>(
        onCancel: () => cancellation.future,
      );
      when(
        () => offline.getCachedCommentsStream(ids: any(named: 'ids')),
      ).thenAnswer((_) => incoming.stream);
      final CommentsCubit cubit = build();
      await cubit.init();
      incoming.add(_comment(1));
      await _waitFor(() => service.requests.length == 1);
      final Future<void> closing = cubit.close();
      try {
        await Future<void>.delayed(Duration.zero);
        lifecycle.add(AppLifecycleState.paused);
        await Future<void>.delayed(Duration.zero);
        expect(translation.state.pendingCount, 1);
      } finally {
        cancellation.complete();
        await closing;
        await incoming.close();
      }
    },
  );

  test('language changes replace queued targets and Off stops work', () async {
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
    await _waitFor(() => service.requests.length == 2);
    setLanguage('fr');
    await _waitFor(() => translation.state.targetLanguage == 'fr');
    service.requests[0].response.complete('Old one');
    service.requests[1].response.complete('Old two');
    await _waitFor(() => service.requests.length == 4);
    expect(
      service.requests.skip(2).every((_Request r) => r.target == 'fr'),
      isTrue,
    );
    setLanguage('');
    await _waitFor(() => !translation.state.configured);
    service.requests[2].response.complete('French one');
    service.requests[3].response.complete('French two');
    await Future<void>.delayed(Duration.zero);
    expect(service.requests, hasLength(4));
  });

  test(
    'hide and show before completion retries the invalidated result',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1)]);
      await _waitFor(() => service.requests.length == 1);
      translation
        ..toggle()
        ..toggle();
      await Future<void>.delayed(Duration.zero);
      service.requests.first.response.complete('Stale');
      await _waitFor(() => service.requests.length == 2);
      service.requests.last.response.complete('Current');
      await _waitFor(
        () =>
            translation.state.translationFor(
              commentId: 1,
              source: 'Comment 1',
            ) ==
            'Current',
      );
    },
  );

  test('a language round trip retries the invalidated active result', () async {
    final CommentsCubit cubit = build();
    load(cubit, <Comment>[_comment(1)]);
    await _waitFor(() => service.requests.length == 1);
    setLanguage('fr');
    await _waitFor(() => translation.state.targetLanguage == 'fr');
    setLanguage('es');
    await _waitFor(() => translation.state.targetLanguage == 'es');
    service.requests.first.response.complete('Stale');
    await _waitFor(
      () => service.requests.skip(1).any((_Request r) => r.target == 'es'),
    );
    final _Request current = service.requests.lastWhere(
      (_Request r) => r.target == 'es',
    );
    current.response.complete('Actual');
    await _waitFor(
      () =>
          translation.state.translationFor(commentId: 1, source: 'Comment 1') ==
          'Actual',
    );
  });

  test(
    'failures wait for explicit retry rather than state completion loops',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      service.requests[0].response.completeError(StateError('Offline'));
      service.requests[1].response.complete('Two');
      await _waitFor(() => service.requests.length == 3);
      service.requests[2].response.complete('Three');
      await _waitFor(() => translation.state.pendingCount == 0);
      cubit.emit(cubit.state.copyWith(status: CommentsStatus.loaded));
      cubit.emit(cubit.state.copyWith(navigationIndex: 0));
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(3));
      translation.retry();
      await _waitFor(() => service.requests.length == 4);
      expect(service.requests.last.id, 1);
    },
  );

  test(
    'collapsed and hidden comments translate while unavailable content skips',
    () async {
      blocklist = const BlocklistState(blocklist: <String>['blocked']);
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[
        _comment(1, collapsed: true),
        _comment(2, parent: 1, level: 1, hiddenByUser: true),
        _comment(3, hidden: true),
        _comment(4, dead: true),
        _comment(5, deleted: true),
        _comment(-1),
        _comment(6, author: 'blocked'),
        _comment(7, text: ' '),
        _comment(8, text: '[delayed]'),
      ]);
      await _waitFor(() => service.requests.length == 2);
      expect(service.requests.map((_Request r) => r.id), <int>[1, 2]);
      service.requests.first.response.complete('One');
      await _waitFor(() => service.requests.length == 3);
      expect(service.requests.last.id, 3);
      service.requests[1].response.complete('Two');
      service.requests[2].response.complete('Three');
      await _waitFor(() => translation.state.pendingCount == 0);
      cubit.uncollapse(cubit.state.comments.first);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(3));
      expect(
        translation.state.translationFor(commentId: 2, source: 'Comment 2'),
        'Two',
      );
      blocklist = const BlocklistState(blocklist: <String>[]);
      blocklistChanges.add(blocklist);
      await _waitFor(() => service.requests.length == 4);
      expect(service.requests.last.id, 6);
    },
  );

  test('dead comments translate only while they are shown', () async {
    final List<Comment> comments = <Comment>[
      _comment(1, text: 'What the author wrote', dead: true),
      _comment(2, text: '[dead]', dead: true),
    ];
    load(build(), comments);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.requests, isEmpty);

    preferences = preferences.copyWithPreference(
      const ShowDeadPreference(val: true),
    );
    load(build(), comments);
    await _waitFor(() => service.requests.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.requests.map((_Request r) => r.id), <int>[1]);
    expect(service.requests.single.source, 'What the author wrote');
  });

  for (final bool collapsedParent in <bool>[true, false]) {
    test(
      'new replies under a ${collapsedParent ? 'collapsed' : 'hidden'} parent '
      'translate before being revealed',
      () async {
        final StreamController<Comment> replies = StreamController<Comment>();
        when(
          () => offline.getCachedCommentsStream(ids: any(named: 'ids')),
        ).thenAnswer((_) => replies.stream);
        final CommentsCubit cubit = build();
        await cubit.init();
        final Comment parent = _comment(
          1,
          kids: <int>[2],
          collapsed: collapsedParent,
          hiddenByUser: !collapsedParent,
        );
        load(cubit, <Comment>[parent]);
        await _waitFor(() => service.requests.length == 1);
        service.requests.single.response.complete('One');
        replies.add(_comment(2, parent: 1));
        await _waitFor(() => service.requests.length == 2);
        expect(service.requests.last.id, 2);
        expect(cubit.state.comments.last.isHiddenByUser, isTrue);
        service.requests.last.response.complete('Two');
        await _waitFor(
          () =>
              translation.state.translationFor(
                commentId: 2,
                source: 'Comment 2',
              ) ==
              'Two',
        );
        expect(cubit.state.comments.last.isHiddenByUser, isTrue);
        await replies.close();
      },
    );
  }

  test(
    'root changes discard comments still queued for the old thread',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      cubit.emit(cubit.state.copyWith(item: _story(id: 200)));
      service.requests[0].response.complete('One');
      service.requests[1].response.complete('Two');
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      load(cubit, <Comment>[_comment(9, parent: 200)]);
      await _waitFor(() => service.requests.length == 3);
      expect(service.requests.last.id, 9);
    },
  );

  test(
    'close cancels orchestration without closing the injected cubit',
    () async {
      final CommentsCubit cubit = build();
      load(cubit, <Comment>[_comment(1), _comment(2), _comment(3)]);
      await _waitFor(() => service.requests.length == 2);
      await cubit.close();
      expect(translation.isClosed, isFalse);
      expect(preferenceChanges.hasListener, isFalse);
      expect(blocklistChanges.hasListener, isFalse);
      expect(lifecycle.hasListener, isFalse);
      setLanguage('fr');
      service.requests[0].response.complete('One');
      service.requests[1].response.complete('Two');
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, hasLength(2));
      expect(translation.state.targetLanguage, 'es');
    },
  );

  test(
    'Off and an unavailable engine leave loaded comments untouched',
    () async {
      preferences = preferences.copyWithPreference(
        const TranslationLanguagePreference(),
      );
      service.available = false;
      final CommentsCubit cubit = build(item: _comment(100));
      load(cubit, <Comment>[_comment(1)]);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, isEmpty);
      expect(translation.state.available, isFalse);
    },
  );
}
