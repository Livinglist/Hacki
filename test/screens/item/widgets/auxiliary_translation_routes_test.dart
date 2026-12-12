import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockCommentsCubit extends MockCubit<CommentsState>
    implements CommentsCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _TranslationService implements TranslationService {
  final List<(int, String, String)> requests = <(int, String, String)>[];

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) async {
    requests.add((commentId, text, targetLanguage));
    return 'Traduit $commentId';
  }
}

const int _rootId = 9001;
const int _ancestorId = 9002;
const int _targetId = 9003;

Comment _comment(int id, {required int parent, bool collapsed = false}) {
  final Comment comment = Comment.fromJson(<String, dynamic>{
    'id': id,
    'parent': parent,
    'by': 'author-$id',
    'text': 'English comment $id',
    'type': 'comment',
  }).copyWith(isCollapsedByUser: collapsed);
  return BuildableComment.fromComment(
    comment,
    elements: LinkifierUtils.linkify(comment.text),
  );
}

void main() {
  late _MockPreferenceCubit preferences;
  late _MockBlocklistCubit blocklist;
  late _MockCommentsCubit comments;
  late _MockAuthBloc auth;
  late _TranslationService service;
  late TranslationCubit translation;
  late CommentCache cache;
  late bool previousHapticsEnabled;

  setUpAll(() {
    registerFallbackValue(_comment(_rootId, parent: 1));
  });

  setUp(() async {
    L10n.reset();
    previousHapticsEnabled = HapticFeedbackUtils.enabled;
    HapticFeedbackUtils.enabled = false;
    preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    blocklist = _MockBlocklistCubit();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(const AuthState.init());
    comments = _MockCommentsCubit();
    when(() => comments.hasNewComment).thenReturn(false);
    when(() => comments.inThreadSearchOffset).thenReturn(0);
    when(
      () => comments.prepareTimeMachineTranslations(any()),
    ).thenAnswer((_) {});
    when(() => comments.clearTimeMachineTranslations()).thenAnswer((_) {});
    cache = CommentCache();
    locator.registerSingleton<CommentCache>(cache);
    service = _TranslationService();
    translation = TranslationCubit(service: service);
    await translation.initialize(targetLanguage: 'fr');
  });

  tearDown(() async {
    await translation.close();
    await comments.close();
    await preferences.close();
    await blocklist.close();
    await auth.close();
    await locator.reset();
    HapticFeedbackUtils.enabled = previousHapticsEnabled;
    L10n.reset();
  });

  Future<void> cacheTranslations(Iterable<Comment> items) async {
    for (final Comment comment in items) {
      await translation.translate(commentId: comment.id, source: comment.text);
    }
  }

  Future<void> pumpThreadRoute(
    WidgetTester tester, {
    required Comment root,
    required Comment target,
    String query = 'traduit',
  }) async {
    tester.view
      ..physicalSize = const Size(800, 1100)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final CommentsState state =
        CommentsState.init(
          isOfflineReading: false,
          item: root,
          fetchMode: FetchMode.eager,
          order: CommentsOrder.natural,
        ).copyWith(
          comments: <Comment>[target],
          matchedComments: <Comment>[target],
          inThreadSearchQuery: query,
          inThreadSearchStatus: Status.success,
        );
    when(() => comments.state).thenReturn(state);

    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              MultiBlocProvider(
                // These thread providers deliberately sit below the navigator.
                // New modal routes must explicitly retain their instances.
                providers: <BlocProvider<dynamic>>[
                  BlocProvider<CommentsCubit>.value(value: comments),
                  BlocProvider<TranslationCubit>.value(value: translation),
                ],
                child: Builder(
                  builder: (BuildContext threadContext) => Scaffold(
                    body: Column(
                      children: <Widget>[
                        TextButton(
                          onPressed: () => DialogProxy.showTimeMachineDialog(
                            threadContext,
                            commentsCubit: comments,
                            comment: target,
                          ),
                          child: const Text('Open ancestors'),
                        ),
                        const InThreadSearchIconButton(),
                      ],
                    ),
                  ),
                ),
              ),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<AuthBloc>.value(value: auth),
        ],
        child: FeatureDiscovery(
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    });
  }

  void expectThreadProviders(WidgetTester tester, int id) {
    final Finder body = find.byWidgetPredicate(
      (Widget widget) => widget is ItemText && widget.item.id == id,
    );
    expect(body, findsOneWidget);
    final BuildContext context = tester.element(body);
    expect(context.read<TranslationCubit>(), same(translation));
    expect(context.read<CommentsCubit>(), same(comments));
  }

  void expectDisplayed(int id, {required bool translated}) {
    expect(
      find
          .text(
            translated ? 'Traduit $id' : 'English comment $id',
            findRichText: true,
          )
          .hitTestable(),
      findsOneWidget,
    );
  }

  Finder highlightedText(String word) => find.byWidgetPredicate(
    (Widget widget) =>
        widget is Text &&
        widget.textSpan is TextSpan &&
        ((widget.textSpan! as TextSpan).children ?? const <InlineSpan>[]).any(
          (InlineSpan span) =>
              span is TextSpan &&
              span.text == word &&
              span.style?.backgroundColor != null,
        ),
  );

  testWidgets('hidden translations keep highlights on the original body', (
    WidgetTester tester,
  ) async {
    final Comment root = _comment(_rootId, parent: 1);
    final Comment target = _comment(_targetId, parent: root.id);
    await cacheTranslations(<Comment>[target]);
    translation.toggle();
    await pumpThreadRoute(tester, root: root, target: target, query: 'english');
    await tester.tap(find.byTooltip('Search in thread'));
    await tester.pumpAndSettle();
    expectDisplayed(target.id, translated: false);
    expect(highlightedText('English'), findsOneWidget);
    expect(service.requests, hasLength(1));
  });

  testWidgets('tapping a Time Machine ancestor jumps from the comment that '
      'opened it', (WidgetTester tester) async {
    final Comment root = _comment(_rootId, parent: 1);
    final Comment ancestor = _comment(_ancestorId, parent: root.id);
    final Comment target = _comment(_targetId, parent: ancestor.id);
    cache
      ..cacheComment(root)
      ..cacheComment(ancestor)
      ..cacheComment(target);
    await cacheTranslations(<Comment>[root, ancestor, target]);
    when(
      () => comments.scrollToComment(any(), origin: any(named: 'origin')),
    ).thenAnswer((_) async {});
    await pumpThreadRoute(tester, root: root, target: target);

    await tester.tap(find.text('Open ancestors'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Traduit $_ancestorId', findRichText: true).hitTestable(),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TimeMachineDialog), findsNothing);
    final List<dynamic> captured = verify(
      () => comments.scrollToComment(
        captureAny(),
        origin: captureAny(named: 'origin'),
      ),
    ).captured;
    expect((captured.first as Comment).id, _ancestorId);
    expect((captured.last as Comment).id, _targetId);
    expect(tester.takeException(), isNull);
  });

  for (final bool collapsed in <bool>[false, true]) {
    testWidgets('Time Machine modal retains translated thread state '
        'for ${collapsed ? 'collapsed' : 'expanded'} comments', (
      WidgetTester tester,
    ) async {
      final Comment root = _comment(_rootId, parent: 1);
      final Comment ancestor = _comment(_ancestorId, parent: root.id);
      final Comment target = _comment(
        _targetId,
        parent: ancestor.id,
        collapsed: collapsed,
      );
      cache
        ..cacheComment(root)
        ..cacheComment(ancestor)
        ..cacheComment(target);
      await cacheTranslations(<Comment>[root, ancestor, target]);
      await pumpThreadRoute(tester, root: root, target: target);

      await tester.tap(find.text('Open ancestors'));
      await tester.pumpAndSettle();
      expect(find.byType(TimeMachineDialog), findsOneWidget);
      verify(() => comments.prepareTimeMachineTranslations(target)).called(1);
      for (final int id in <int>[_rootId, _ancestorId, _targetId]) {
        expectThreadProviders(tester, id);
        expectDisplayed(id, translated: true);
      }
      expect(service.requests, hasLength(3));

      translation.toggle();
      await tester.pumpAndSettle();
      for (final int id in <int>[_rootId, _ancestorId, _targetId]) {
        expectDisplayed(id, translated: false);
      }
      translation.toggle();
      await tester.pumpAndSettle();
      expectDisplayed(_targetId, translated: true);
      expect(service.requests, hasLength(3));

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(TimeMachineDialog), findsNothing);
      verify(() => comments.clearTimeMachineTranslations()).called(1);
      expect(translation.isClosed, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in-thread search route retains translated thread state '
        'for ${collapsed ? 'collapsed' : 'expanded'} matches', (
      WidgetTester tester,
    ) async {
      final Comment root = _comment(_rootId, parent: 1);
      final Comment target = _comment(
        _targetId,
        parent: root.id,
        collapsed: collapsed,
      );
      await cacheTranslations(<Comment>[target]);
      await pumpThreadRoute(tester, root: root, target: target);

      await tester.tap(find.byTooltip('Search in thread'));
      await tester.pumpAndSettle();
      verify(() => comments.setInThreadSearchActive(true)).called(1);
      expectThreadProviders(tester, target.id);
      expectDisplayed(target.id, translated: true);
      expect(highlightedText('Traduit'), findsOneWidget);
      expect(service.requests, hasLength(1));

      translation.toggle();
      await tester.pumpAndSettle();
      expectDisplayed(target.id, translated: false);
      expect(highlightedText('Traduit'), findsNothing);
      translation.toggle();
      await tester.pumpAndSettle();
      expectDisplayed(target.id, translated: true);
      expect(highlightedText('Traduit'), findsOneWidget);
      expect(service.requests, hasLength(1));

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Search in thread'), findsOneWidget);
      verify(() => comments.setInThreadSearchActive(false)).called(1);
      expect(translation.isClosed, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
