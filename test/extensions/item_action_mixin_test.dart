import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/item_action_mixin.dart';
import 'package:hacki/models/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _ShareButton extends StatefulWidget {
  const _ShareButton(this.item);

  final Item item;

  @override
  State<_ShareButton> createState() => _ShareButtonState();
}

class _ShareButtonState extends State<_ShareButton> with ItemActionMixin {
  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: () => onShareTapped(widget.item, _shareOrigin),
      child: const Text('Share item'),
    );
  }
}

const Rect _shareOrigin = Rect.fromLTWH(10, 20, 30, 40);
const int _storyId = 50508845;
const String _title = "Japan's Hometown Tax (2018)";
const String _articleUrl = 'https://example.com/hometown-tax';
const String _hnUrl = '${Constants.hackerNewsItemLinkPrefix}$_storyId';

Story _story({String title = _title, String url = _articleUrl}) {
  return Story.fromJson(<String, dynamic>{
    'id': _storyId,
    'title': title,
    'url': url,
  });
}

void main() {
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel shareChannel = MethodChannel(
    'dev.fluttercommunity.plus/share',
  );
  late _MockPreferenceCubit preferenceCubit;
  late List<MethodCall> shareCalls;

  setUp(() {
    preferenceCubit = _MockPreferenceCubit();
    when(() => preferenceCubit.state).thenReturn(PreferenceState.init());
    shareCalls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, (
      MethodCall call,
    ) async {
      shareCalls.add(call);
      return '';
    });
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, null);
  });

  Future<void> openShareOptions(
    WidgetTester tester, {
    required Item item,
    bool includeTitle = false,
  }) async {
    when(() => preferenceCubit.state).thenReturn(
      PreferenceState.init().copyWithPreference(
        IncludeTitleWhenSharingLinksPreference(val: includeTitle),
      ),
    );
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: _ShareButton(item)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<PreferenceCubit>.value(
        value: preferenceCubit,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.text('Share item'));
    await tester.pumpAndSettle();
  }

  Map<dynamic, dynamic> sharedArguments() {
    expect(shareCalls, hasLength(1));
    expect(shareCalls.single.method, 'share');
    final Map<dynamic, dynamic> arguments =
        shareCalls.single.arguments as Map<dynamic, dynamic>;
    expect(arguments['originX'], _shareOrigin.left);
    expect(arguments['originY'], _shareOrigin.top);
    expect(arguments['originWidth'], _shareOrigin.width);
    expect(arguments['originHeight'], _shareOrigin.height);
    return arguments;
  }

  for (final MapEntry<String, String> link in <String, String>{
    'Link to article': _articleUrl,
    'Link to HN': _hnUrl,
  }.entries) {
    testWidgets('${link.key} shares only the URL by default', (
      WidgetTester tester,
    ) async {
      await openShareOptions(tester, item: _story());
      await tester.tap(find.text(link.key));
      await tester.pumpAndSettle();

      final Map<dynamic, dynamic> arguments = sharedArguments();
      expect(arguments['uri'], link.value);
      expect(arguments, isNot(contains('text')));
    });

    testWidgets('${link.key} includes the title when enabled', (
      WidgetTester tester,
    ) async {
      await openShareOptions(
        tester,
        item: _story(title: '  $_title  '),
        includeTitle: true,
      );
      await tester.tap(find.text(link.key));
      await tester.pumpAndSettle();

      final Map<dynamic, dynamic> arguments = sharedArguments();
      expect(arguments['text'], '$_title - ${link.value}');
      expect(arguments, isNot(contains('uri')));
    });
  }

  testWidgets('self-post shares the title with its HN link', (
    WidgetTester tester,
  ) async {
    await openShareOptions(tester, item: _story(url: ''), includeTitle: true);
    expect(find.text('Link to article'), findsNothing);
    await tester.tap(find.text('Link to HN'));
    await tester.pumpAndSettle();

    expect(sharedArguments()['text'], '$_title - $_hnUrl');
  });

  testWidgets('comments still share only their HN link', (
    WidgetTester tester,
  ) async {
    await openShareOptions(
      tester,
      item: Comment.fromJson(const <String, dynamic>{
        'id': _storyId,
        'text': 'A comment with no title',
      }),
      includeTitle: true,
    );
    expect(find.text('Link to article'), findsNothing);
    await tester.tap(find.text('Link to HN'));
    await tester.pumpAndSettle();

    final Map<dynamic, dynamic> arguments = sharedArguments();
    expect(arguments['uri'], _hnUrl);
    expect(arguments, isNot(contains('text')));
  });

  testWidgets('blank titles do not add a separator to the link', (
    WidgetTester tester,
  ) async {
    await openShareOptions(
      tester,
      item: _story(title: '  '),
      includeTitle: true,
    );
    await tester.tap(find.text('Link to article'));
    await tester.pumpAndSettle();

    final Map<dynamic, dynamic> arguments = sharedArguments();
    expect(arguments['uri'], _articleUrl);
    expect(arguments, isNot(contains('text')));
  });

  testWidgets('dismissing the options does not share anything', (
    WidgetTester tester,
  ) async {
    await openShareOptions(tester, item: _story(), includeTitle: true);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('Link to HN'), findsNothing);
    expect(shareCalls, isEmpty);
  });
}
