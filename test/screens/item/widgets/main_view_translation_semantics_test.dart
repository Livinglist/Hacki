import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart' show LinkifyElement;
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../mocks/mocks.dart';

class _MockCommentsCubit extends MockCubit<CommentsState>
    implements CommentsCubit {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _FakeScrollNotification extends Fake implements ScrollNotification {}

class _TranslationService implements TranslationService {
  final Completer<String> response = Completer<String>();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) => response.future;
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeScrollNotification());
  });

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
  });

  tearDown(() async {
    await locator.reset();
  });

  void testRootTranslation({required bool tablet, required bool story}) {
    final String kind = story ? 'story' : 'comment';
    testWidgets('root $kind body and semantics follow translation and edits on '
        '${tablet ? 'tablet' : 'phone'}', (WidgetTester tester) async {
      L10n.reset();
      addTearDown(L10n.reset);
      const String title = 'Ask HN: What are you working on?';
      const String originalBody = 'Unique English root body.';
      const String translatedBody = 'Texte unique en français.';
      Item rootWithBody(String body) {
        final Map<String, dynamic> json = <String, dynamic>{
          'id': 1,
          'by': 'alice',
          'text': body,
          'time': 1700000000,
          if (story) 'title': title,
        };
        final List<LinkifyElement> elements = LinkifierUtils.linkify(body);
        return story
            ? BuildableStory.fromStory(Story.fromJson(json), elements: elements)
            : BuildableComment.fromComment(
                Comment.fromJson(json),
                elements: elements,
              );
      }

      final Item root = rootWithBody(originalBody);
      final _MockCommentsCubit comments = _MockCommentsCubit();
      final CommentsState initialComments = CommentsState.init(
        item: root,
        isOfflineReading: false,
        fetchMode: FetchMode.eager,
        order: CommentsOrder.natural,
      ).copyWith(status: CommentsStatus.loaded);
      final StreamController<CommentsState> commentStates =
          StreamController<CommentsState>.broadcast();
      whenListen(comments, commentStates.stream, initialState: initialComments);
      final ItemScrollController scrollController = ItemScrollController();
      final ItemPositionsListener positions = ItemPositionsListener.create();
      when(() => comments.itemScrollController).thenReturn(scrollController);
      when(() => comments.itemPositionsListener).thenReturn(positions);
      when(() => comments.onThreadScrollNotification(any())).thenReturn(false);
      final _MockPreferenceCubit preferences = _MockPreferenceCubit();
      when(() => preferences.state).thenReturn(PreferenceState.init());
      final _MockAuthBloc auth = _MockAuthBloc();
      when(() => auth.state).thenReturn(const AuthState.init());
      final _MockStoriesBloc stories = _MockStoriesBloc();
      when(() => stories.state).thenReturn(const StoriesState.init());
      final _TranslationService service = _TranslationService();
      final TranslationCubit translation = TranslationCubit(service: service);
      await translation.initialize(targetLanguage: 'fr');
      final Future<void> request = translation.translate(
        commentId: root.id,
        source: root.text,
      );
      unawaited(request);
      final TextEditingController editing = TextEditingController();
      final SemanticsHandle semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<CommentsCubit>.value(value: comments),
              BlocProvider<PreferenceCubit>.value(value: preferences),
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<StoriesBloc>.value(value: stories),
              BlocProvider<TranslationCubit>.value(value: translation),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MainView(
                  scrollOffsetListener: ScrollOffsetListener.create(),
                  commentEditingController: editing,
                  preferenceState: preferences.state,
                  splitViewEnabled: tablet,
                  onMoreTapped: (_, __) {},
                  onShareTapped: (_, __) async {},
                  onStoryUrlTapped: () {},
                  shouldMarkNewComment: false,
                  indentPadding: 8,
                  indentLineWidth: 2,
                  topPadding: 0,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final Finder originalSemantics = find.bySemanticsLabel(
          RegExp(RegExp.escape(originalBody)),
        );
        final Finder translatedSemantics = find.bySemanticsLabel(
          RegExp(RegExp.escape(translatedBody)),
        );
        expect(originalSemantics, findsWidgets);
        service.response.complete(translatedBody);
        await request;
        await tester.pumpAndSettle();
        expect(translatedSemantics, findsWidgets);
        expect(originalSemantics, findsNothing);
        expect(find.text(translatedBody), findsOneWidget);
        if (story) expect(find.text(title), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Posted by alice')), findsWidgets);

        translation.toggle();
        await tester.pumpAndSettle();
        expect(originalSemantics, findsWidgets);
        expect(translatedSemantics, findsNothing);
        expect(find.text(originalBody), findsOneWidget);
        expect(root.text, originalBody);

        translation.toggle();
        await tester.pumpAndSettle();
        expect(find.text(translatedBody), findsOneWidget);
        const String editedBody = 'Edited English root body.';
        commentStates.add(
          initialComments.copyWith(item: rootWithBody(editedBody)),
        );
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(editedBody))),
          findsWidgets,
        );
        expect(originalSemantics, findsNothing);
        expect(translatedSemantics, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await commentStates.close();
        editing.dispose();
        await translation.close();
      }
    });
  }

  for (final bool tablet in <bool>[false, true]) {
    testRootTranslation(tablet: tablet, story: false);
    testRootTranslation(tablet: tablet, story: true);
  }
}
