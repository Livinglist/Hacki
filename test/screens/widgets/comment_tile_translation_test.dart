import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockCommentsCubit extends MockCubit<CommentsState>
    implements CommentsCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _FakeTranslationService implements TranslationService {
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
    return _translated;
  }
}

const int _commentId = 42;
const String _author = 'comment-author';
const String _source = 'This comment is written in English.';
const String _translated = 'Ce commentaire est écrit en français.';

Comment _comment({bool collapsed = false}) => BuildableComment.fromComment(
  Comment.fromJson(const <String, dynamic>{
    'id': _commentId,
    'parent': 1,
    'by': _author,
    'text': _source,
    'type': 'comment',
  }).copyWith(isCollapsedByUser: collapsed),
  elements: LinkifierUtils.linkify(_source),
);

void main() {
  late _MockPreferenceCubit preferences;
  late _MockBlocklistCubit blocklist;
  late _MockCommentsCubit comments;
  late _MockAuthBloc auth;
  late _FakeTranslationService service;
  late TranslationCubit translation;
  late StreamController<CommentsState> commentStates;
  late CommentsState currentComments;
  late bool previousHapticsEnabled;

  setUpAll(() {
    registerFallbackValue(_comment());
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
    commentStates = StreamController<CommentsState>.broadcast();
    when(() => comments.collapsedCount(any())).thenReturn((0, 0));
    when(() => comments.isCommentLocked(any())).thenReturn(false);
    when(
      () => comments.itemPositionsListener,
    ).thenReturn(ItemPositionsListener.create());
    service = _FakeTranslationService();
    translation = TranslationCubit(service: service);
    await translation.initialize(targetLanguage: 'fr');
  });

  tearDown(() async {
    await commentStates.close();
    await translation.close();
    await comments.close();
    await preferences.close();
    await blocklist.close();
    await auth.close();
    HapticFeedbackUtils.enabled = previousHapticsEnabled;
    L10n.reset();
  });

  void setCollapsed(bool collapsed) {
    currentComments = currentComments.copyWith(
      comments: <Comment>[_comment(collapsed: collapsed)],
    );
    commentStates.add(currentComments);
  }

  Future<void> pumpTile(
    WidgetTester tester, {
    bool initiallyCollapsed = false,
  }) async {
    final Comment comment = _comment(collapsed: initiallyCollapsed);
    await translation.translate(commentId: comment.id, source: comment.text);
    currentComments = CommentsState.init(
      isOfflineReading: false,
      item: comment,
      fetchMode: FetchMode.eager,
      order: CommentsOrder.natural,
    ).copyWith(comments: <Comment>[comment]);
    whenListen(comments, commentStates.stream, initialState: currentComments);
    when(() => comments.collapse(any())).thenAnswer((_) => setCollapsed(true));
    when(
      () => comments.uncollapse(any()),
    ).thenAnswer((_) => setCollapsed(false));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<CommentsCubit>.value(value: comments),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<TranslationCubit>.value(value: translation),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: BlocBuilder<CommentsCubit, CommentsState>(
                builder: (BuildContext context, CommentsState state) =>
                    CommentTile(
                      comment: state.comments.single,
                      fetchMode: FetchMode.eager,
                      translate: true,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  Finder preview(String text) => find.byWidgetPredicate(
    (Widget widget) =>
        widget is Text && widget.data == text && widget.maxLines == 1,
  );

  void expectExpandedBody(WidgetTester tester, String text) {
    final Finder body = find
        .descendant(
          of: find.byType(ItemText),
          matching: find.byType(SelectableText),
        )
        .hitTestable();
    expect(body, findsOneWidget);
    expect(tester.widget<SelectableText>(body).textSpan!.toPlainText(), text);
  }

  for (final bool initiallyCollapsed in <bool>[false, true]) {
    testWidgets(
      '${initiallyCollapsed ? 'uncollapse' : 'collapse'} keeps both crossfade '
      'children translated during animation',
      (WidgetTester tester) async {
        await pumpTile(tester, initiallyCollapsed: initiallyCollapsed);

        await tester.tap(find.text(_author));
        await tester.pump();
        for (int frame = 0; frame < 3; frame++) {
          await tester.pump(const Duration(milliseconds: 75));
          final Finder body = find.descendant(
            of: find.byType(ItemText),
            matching: find.byType(SelectableText),
          );
          expect(body, findsOneWidget);
          expect(
            tester.widget<SelectableText>(body).textSpan!.toPlainText(),
            _translated,
          );
          expect(preview(_translated), findsOneWidget);
          expect(preview(_source), findsNothing);

          final Finder crossFade = find.ancestor(
            of: find.byType(ItemText),
            matching: find.byType(AnimatedCrossFade),
          );
          final Iterable<FadeTransition> fadingChildren = tester
              .widgetList<FadeTransition>(
                find.descendant(
                  of: crossFade,
                  matching: find.byType(FadeTransition),
                ),
              );
          expect(fadingChildren, hasLength(2));
          expect(
            fadingChildren.map((FadeTransition child) => child.opacity.value),
            everyElement(inExclusiveRange(0, 1)),
          );
          expect(service.requests, hasLength(1));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('collapsed preview shares translated body and original toggle', (
    WidgetTester tester,
  ) async {
    await pumpTile(tester);
    expectExpandedBody(tester, _translated);
    expect(service.requests, <(int, String, String)>[
      (_commentId, _source, 'fr'),
    ]);

    await tester.tap(find.text(_author));
    await tester.pumpAndSettle();
    verify(() => comments.collapse(any())).called(1);
    expect(preview(_translated).hitTestable(), findsOneWidget);
    expect(preview(_source).hitTestable(), findsNothing);
    expect(service.requests, hasLength(1));

    translation.toggle();
    await tester.pumpAndSettle();
    expect(preview(_source).hitTestable(), findsOneWidget);
    expect(preview(_translated).hitTestable(), findsNothing);
    expect(service.requests, hasLength(1));

    translation.toggle();
    await tester.pumpAndSettle();
    expect(preview(_translated).hitTestable(), findsOneWidget);

    await tester.tap(find.text(_author));
    await tester.pumpAndSettle();
    verify(() => comments.uncollapse(any())).called(1);
    expectExpandedBody(tester, _translated);
    expect(service.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('initially collapsed comment reuses controller translation', (
    WidgetTester tester,
  ) async {
    await pumpTile(tester, initiallyCollapsed: true);
    expect(preview(_translated).hitTestable(), findsOneWidget);
    expect(service.requests, <(int, String, String)>[
      (_commentId, _source, 'fr'),
    ]);

    await tester.tap(find.text(_author));
    await tester.pumpAndSettle();
    expectExpandedBody(tester, _translated);
    expect(service.requests, hasLength(1));

    await tester.tap(find.text(_author));
    await tester.pumpAndSettle();
    expect(preview(_translated).hitTestable(), findsOneWidget);
    expect(service.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
