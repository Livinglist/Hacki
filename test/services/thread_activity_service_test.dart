import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/services/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('hacki/thread_activity');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final List<Object?> calls = <Object?>[];
  final Story story = Story.fromJson(const <String, Object>{
    'id': 101,
    'title': 'A discussion',
    'type': 'story',
  });

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(call.method, 'setThread');
      calls.add(call.arguments);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> show(
    ThreadActivityService service, {
    List<Comment> comments = const <Comment>[],
    NetworkProxy proxy = const NetworkProxy.none(),
  }) => service.show(
    story: story,
    comments: comments,
    blocked: const <String>['blocked'],
    keywords: const <String>{'spoiler'},
    proxy: proxy,
  );

  test(
    'previews the latest visible reply regardless of thread order',
    () async {
      final ThreadActivityService service = ThreadActivityService();
      final List<Comment> comments = <Comment>[
        for (final int id in <int>[1, 7, 6, 5, 4, 3, 2])
          Comment.fromJson(<String, Object>{
            'id': id,
            'parent': id == 3 ? 1 : story.id,
            'time': id,
            'by': id == 5 ? 'blocked' : 'author$id',
            'text': id == 6 ? 'SPOILER' : 'Reply $id',
            'deleted': id == 7,
            'dead': id == 4,
          }),
      ];
      await show(
        service,
        comments: comments,
        proxy: const NetworkProxy(
          isEnabled: true,
          host: 'localhost',
          port: 8000,
        ),
      );
      expect(calls.single, <String, Object>{
        'id': story.id,
        'title': story.title,
        'author': 'author3',
        'preview': 'Reply 3',
        'options': <String, Object>{
          'blocked': <String>['blocked'],
          'keywords': <String>['spoiler'],
          'proxyHost': 'localhost',
          'proxyPort': 8000,
        },
      });
      await service.clear();
    },
  );

  test('disposing an old route leaves the current story registered', () async {
    final ThreadActivityService first = ThreadActivityService();
    final ThreadActivityService second = ThreadActivityService();
    await show(first);
    await show(second);
    await first.clear();
    expect(calls, hasLength(2));
    expect(calls.last, isNot(contains('preview')));
    await second.clear();
    expect(calls.last, isNull);
  });
}
