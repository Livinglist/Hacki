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
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:visibility_detector/visibility_detector.dart';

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

  for (final bool tablet in <bool>[false, true]) {
    testWidgets('root comment semantics follow translation on '
        '${tablet ? 'tablet' : 'phone'}', (WidgetTester tester) async {
      L10n.reset();
      final Duration visibilityInterval =
          VisibilityDetectorController.instance.updateInterval;
      VisibilityDetectorController.instance.updateInterval = Duration.zero;
      addTearDown(() {
        VisibilityDetectorController.instance.updateInterval =
            visibilityInterval;
        L10n.reset();
      });
      const String originalBody = 'Unique English root comment body.';
      const String translatedBody = 'Corps unique du commentaire racine.';
      final BuildableComment root = BuildableComment.fromComment(
        Comment.fromJson(const <String, dynamic>{
          'id': 1,
          'by': 'alice',
          'text': originalBody,
          'time': 1700000000,
        }),
        elements: LinkifierUtils.linkify(originalBody),
      );
      final _MockCommentsCubit comments = _MockCommentsCubit();
      when(() => comments.state).thenReturn(
        CommentsState.init(
          item: root,
          isOfflineReading: false,
          fetchMode: FetchMode.eager,
          order: CommentsOrder.natural,
        ).copyWith(status: CommentsStatus.loaded),
      );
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
        await tester.pumpAndSettle();
        expect(translatedSemantics, findsWidgets);
        expect(originalSemantics, findsNothing);
        expect(find.bySemanticsLabel(RegExp('Posted by alice')), findsWidgets);

        translation.toggle();
        await tester.pumpAndSettle();
        expect(originalSemantics, findsWidgets);
        expect(translatedSemantics, findsNothing);
        expect(root.text, originalBody);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        editing.dispose();
        await translation.close();
      }
    });
  }
}
