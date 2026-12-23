import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

class _MockCommentsCubit extends MockCubit<CommentsState>
    implements CommentsCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockFilterCubit extends MockCubit<FilterState> implements FilterCubit {}

class _MockNetworkProxyCubit extends MockCubit<NetworkProxyState>
    implements NetworkProxyCubit {}

void main() {
  const MethodChannel channel = MethodChannel('hacki/thread_activity');
  final Story story = Story.fromJson(const <String, dynamic>{
    'id': 42,
    'title': 'A discussion',
    'type': 'story',
  });
  final Comment comment = Comment.fromJson(const <String, dynamic>{
    'id': 43,
    'parent': 42,
    'type': 'comment',
    'by': 'alice',
    'text': 'First reply',
  });
  final CommentsState initial = CommentsState.init(
    isOfflineReading: false,
    item: story,
    fetchMode: FetchMode.eager,
    order: CommentsOrder.natural,
  );
  late _MockCommentsCubit comments;
  late List<MethodCall> calls;

  Future<void> pumpBinding(
    WidgetTester tester,
    CommentsState state, {
    Stream<CommentsState> changes = const Stream<CommentsState>.empty(),
  }) async {
    calls = <MethodCall>[];
    final TestDefaultBinaryMessenger messenger =
        tester.binding.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return null;
          });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    comments = _MockCommentsCubit();
    whenListen(comments, changes, initialState: state);
    when(
      () => comments.refresh(onError: null, preservePosition: true),
    ).thenAnswer((_) async {});
    final _MockBlocklistCubit blocklist = _MockBlocklistCubit();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    final _MockFilterCubit filter = _MockFilterCubit();
    when(() => filter.state).thenReturn(FilterState.init());
    final _MockNetworkProxyCubit proxy = _MockNetworkProxyCubit();
    when(() => proxy.state).thenReturn(
      const NetworkProxyState(
        proxy: NetworkProxy.none(),
        isAppliedToWebViews: false,
      ),
    );

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<CommentsCubit>.value(value: comments),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<FilterCubit>.value(value: filter),
          BlocProvider<NetworkProxyCubit>.value(value: proxy),
        ],
        child: const ThreadActivityBinding(),
      ),
    );
  }

  void resumeFromBackground(WidgetTester tester) {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('registers the visible story and clears it on removal', (
    WidgetTester tester,
  ) async {
    await pumpBinding(tester, initial);
    expect(calls.single.method, 'setThread');
    expect(calls.single.arguments, containsPair('id', story.id));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(calls, hasLength(2));
    expect(calls.last.method, 'setThread');
    expect(calls.last.arguments, isNull);
  });

  testWidgets('updates the preview when comments finish loading', (
    WidgetTester tester,
  ) async {
    await pumpBinding(
      tester,
      initial,
      changes: Stream<CommentsState>.value(
        initial.copyWith(
          comments: <Comment>[comment],
          status: CommentsStatus.allLoaded,
        ),
      ),
    );
    await tester.pump();
    expect(calls, hasLength(2));
    expect(calls.last.arguments, containsPair('preview', comment.text));
  });

  for (final MapEntry<String, CommentsState> entry in <String, CommentsState>{
    'offline stories': initial.copyWith(isOfflineReading: true),
    'comment threads': initial.copyWith(item: comment),
    'single-comment views': initial.copyWith(onlyShowTargetComment: true),
  }.entries) {
    testWidgets('skips registration and refresh for ${entry.key}', (
      WidgetTester tester,
    ) async {
      await pumpBinding(tester, entry.value);
      resumeFromBackground(tester);
      expect(calls, isEmpty);
      verifyNever(
        () => comments.refresh(onError: null, preservePosition: true),
      );
    });
  }

  testWidgets('refreshes on return from the background only', (
    WidgetTester tester,
  ) async {
    await pumpBinding(tester, initial);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    verifyNever(() => comments.refresh(onError: null, preservePosition: true));

    resumeFromBackground(tester);
    verify(
      () => comments.refresh(onError: null, preservePosition: true),
    ).called(1);
  });
}
