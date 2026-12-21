import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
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

const String _written = 'What the author wrote before it was killed.';

final Comment _dead = BuildableComment.fromComment(
  Comment.fromJson(const <String, dynamic>{
    'id': 42,
    'parent': 1,
    'by': 'comment-author',
    'text': _written,
    'dead': true,
    'type': 'comment',
  }),
  elements: LinkifierUtils.linkify(_written),
);

void main() {
  late _MockPreferenceCubit preferences;
  late _MockBlocklistCubit blocklist;
  late _MockCommentsCubit comments;
  late _MockAuthBloc auth;
  late bool previousHapticsEnabled;

  setUp(() {
    L10n.reset();
    previousHapticsEnabled = HapticFeedbackUtils.enabled;
    HapticFeedbackUtils.enabled = false;
    preferences = _MockPreferenceCubit();
    blocklist = _MockBlocklistCubit();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(const AuthState.init());
    comments = _MockCommentsCubit();
    when(() => comments.hasNewComment).thenReturn(false);
    when(() => comments.inThreadSearchOffset).thenReturn(0);
    when(
      () => comments.search(
        any(),
        author: any(named: 'author'),
        isNewSelected: any(named: 'isNewSelected'),
        isDeadSelected: any(named: 'isDeadSelected'),
      ),
    ).thenAnswer((_) async {});
  });

  tearDown(() async {
    await comments.close();
    await preferences.close();
    await blocklist.close();
    await auth.close();
    HapticFeedbackUtils.enabled = previousHapticsEnabled;
    L10n.reset();
  });

  Future<void> openSearch(
    WidgetTester tester, {
    required bool showDead,
    bool isDeadSelected = false,
    String query = '',
  }) async {
    when(() => preferences.state).thenReturn(
      PreferenceState.init().copyWithPreference(
        ShowDeadPreference(val: showDead),
      ),
    );
    when(() => comments.state).thenReturn(
      CommentsState.init(
        isOfflineReading: false,
        item: Story.fromJson(const <String, dynamic>{
          'id': 1,
          'by': 'op',
          'title': 'Story',
        }),
        fetchMode: FetchMode.eager,
        order: CommentsOrder.natural,
      ).copyWith(
        comments: <Comment>[_dead],
        matchedComments: isDeadSelected ? <Comment>[_dead] : <Comment>[],
        inThreadSearchQuery: query,
        isDeadInSearchSelected: isDeadSelected,
        inThreadSearchStatus: Status.success,
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<CommentsCubit>.value(value: comments),
        ],
        child: FeatureDiscovery(
          child: const MaterialApp(
            home: Scaffold(body: InThreadSearchIconButton()),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Search in thread'));
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  final Finder chip = find.widgetWithText(CustomChip, 'dead');

  testWidgets('offers no dead chip unless dead comments are shown', (
    WidgetTester tester,
  ) async {
    await openSearch(tester, showDead: false);

    expect(find.widgetWithText(CustomChip, 'by OP'), findsOneWidget);
    expect(chip, findsNothing);
  });

  testWidgets('tapping the dead chip filters for dead comments', (
    WidgetTester tester,
  ) async {
    await openSearch(tester, showDead: true, query: 'killed');

    expect(tester.widget<CustomChip>(chip).selected, isFalse);

    await tester.tap(chip);
    await tester.pump();

    verify(() => comments.search('killed', isDeadSelected: true)).called(1);
  });

  testWidgets('a selected dead chip lists dead comments and can be cleared', (
    WidgetTester tester,
  ) async {
    await openSearch(tester, showDead: true, isDeadSelected: true);

    expect(tester.widget<CustomChip>(chip).selected, isTrue);
    expect(find.textContaining(_written, findRichText: true), findsWidgets);

    await tester.tap(chip);
    await tester.pump();

    verify(() => comments.search('')).called(1);
  });

  testWidgets('typing keeps the dead filter selected', (
    WidgetTester tester,
  ) async {
    await openSearch(tester, showDead: true, isDeadSelected: true);

    await tester.enterText(find.byType(TextField), 'rust');
    await tester.pump(const Duration(seconds: 2));

    verify(() => comments.search('rust', isDeadSelected: true)).called(1);
  });
}
