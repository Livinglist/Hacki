import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/home/widgets/hn_list_view.dart';
import 'package:hacki/screens/screens.dart' show ItemScreenArgs;
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../mocks/mocks.dart';
import '../../golden_test_utils.dart';

class _MockWebRepository extends Mock implements HackerNewsWebRepository {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockSplitViewCubit extends MockCubit<SplitViewState>
    implements SplitViewCubit {}

void main() {
  late _MockWebRepository web;
  late _MockStoriesBloc stories;
  late _MockBlocklistCubit blocklist;
  late _MockSplitViewCubit splitView;

  setUp(() {
    web = _MockWebRepository();
    locator
      ..registerSingleton<Logger>(MockLogger())
      ..registerSingleton<HackerNewsWebRepository>(web);
    stories = _MockStoriesBloc();
    blocklist = _MockBlocklistCubit();
    splitView = _MockSplitViewCubit();
    when(() => stories.state).thenReturn(const StoriesState.init());
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    when(
      () => splitView.state,
    ).thenReturn(const SplitViewState.init().copyWith(enabled: true));
  });

  tearDown(() async {
    await stories.close();
    await blocklist.close();
    await splitView.close();
    await locator.reset();
  });

  Future<void> pumpList(WidgetTester tester, StoryType type) =>
      tester.pumpGolden(
        MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<StoriesBloc>.value(value: stories),
            BlocProvider<BlocklistCubit>.value(value: blocklist),
            BlocProvider<SplitViewCubit>.value(value: splitView),
          ],
          child: HnListView(type: type, header: const Text('Pins')),
        ),
        preferenceState: PreferenceState.init(),
        size: const Size(390, 844),
      );

  testWidgets('shows ranked users with the home header', (
    WidgetTester tester,
  ) async {
    when(web.fetchLeaders).thenAnswer((_) async => <String>['alice', 'bob']);
    await pumpList(tester, StoryType.leaders);
    expect(find.text('Pins'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('Load Page 2'), findsNothing);
  });

  testWidgets('shows the color swatch alongside its hex value', (
    WidgetTester tester,
  ) async {
    when(web.fetchTopColors).thenAnswer((_) async => <String>['#ff6600']);
    await pumpList(tester, StoryType.topColors);
    final CircleAvatar swatch = tester.widget(find.byType(CircleAvatar));
    expect(swatch.backgroundColor, const Color(0xffff6600));
    expect(find.text('#ff6600'), findsOneWidget);
  });

  testWidgets(
    'opens comments and retries failed pages without losing the thread list',
    (WidgetTester tester) async {
      final Comment first = Comment.fromJson(const <String, dynamic>{
        'id': 10,
        'by': 'alice',
        'text': 'Earlier comment',
      });
      final Comment second = Comment.fromJson(const <String, dynamic>{
        'id': 11,
        'by': 'bob',
        'text': 'Later comment',
      });
      const StoryType type = StoryType.highlights;
      when(() => web.hasNextPage(type)).thenReturn(true);
      when(
        () => web.fetchListComments(type, page: 1),
      ).thenAnswer((_) async => <Comment>[first]);
      when(
        () => web.fetchListComments(type, page: 2),
      ).thenThrow(Exception('unavailable'));
      await pumpList(tester, type);
      await tester.tap(find.byType(CommentTile));
      verify(
        () => splitView.updateItemScreenArgs(ItemScreenArgs(item: first)),
      ).called(1);

      await tester.tap(find.text('Load Page 2'));
      await tester.pumpAndSettle();
      expect(find.text('alice'), findsOneWidget);
      when(
        () => web.fetchListComments(type, page: 2),
      ).thenAnswer((_) async => <Comment>[first, second]);
      when(() => web.hasNextPage(type)).thenReturn(false);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentTile), findsNWidgets(2));
      expect(find.text('Load Page 3'), findsNothing);
      expect(find.text('bob'), findsOneWidget);
    },
  );

  testWidgets('skips web requests during offline reading', (
    WidgetTester tester,
  ) async {
    when(
      () => stories.state,
    ).thenReturn(const StoriesState.init().copyWith(isOfflineReading: true));
    await pumpList(tester, StoryType.leaders);
    expect(find.byType(OfflineBanner), findsOneWidget);
    verifyNever(web.fetchLeaders);
  });
}
