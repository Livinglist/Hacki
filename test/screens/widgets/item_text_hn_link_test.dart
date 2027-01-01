import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/widgets/item_text.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

void main() {
  const String itemLink = 'https://news.ycombinator.com/item?id=1234';
  const String light = 'HapticFeedbackType.lightImpact';
  const MethodChannel launcher = MethodChannel(
    'plugins.flutter.io/url_launcher',
  );
  late MockHackerNewsRepository repository;
  late _MockPreferenceCubit preferences;
  late bool hapticsEnabled;
  late List<String> haptics;
  late List<String> externalLinks;
  String? copiedText;

  setUp(() {
    repository = MockHackerNewsRepository();
    when(
      () => repository.fetchItem(id: any(named: 'id')),
    ).thenAnswer((_) async => null);
    locator.registerSingleton<HackerNewsRepository>(repository);
    preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    hapticsEnabled = HapticFeedbackUtils.enabled;
    HapticFeedbackUtils.enabled = true;
    haptics = <String>[];
    externalLinks = <String>[];
    copiedText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        } else if (call.method == 'Clipboard.setData') {
          copiedText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String;
        }
        return null;
      })
      ..setMockMethodCallHandler(launcher, (MethodCall call) async {
        if (call.method == 'canLaunch') {
          externalLinks.add(
            (call.arguments as Map<dynamic, dynamic>)['url'] as String,
          );
        }
        return false;
      });
  });

  tearDown(() async {
    HapticFeedbackUtils.enabled = hapticsEnabled;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(launcher, null);
    await preferences.close();
    await locator.reset();
  });

  Future<Finder> pumpLink(
    WidgetTester tester,
    String url, {
    String searchQuery = '',
  }) async {
    await tester.pumpWidget(
      BlocProvider<PreferenceCubit>.value(
        value: preferences,
        child: MaterialApp(
          home: Scaffold(
            body: ItemText(
              item: BuildableComment.fromComment(
                Comment.fromJson(<String, dynamic>{'id': 1, 'text': url}),
                elements: LinkifierUtils.linkify(url),
              ),
              textScaler: TextScaler.noScaling,
              selectable: true,
              searchQuery: searchQuery,
            ),
          ),
        ),
      ),
    );
    return find.text(url, findRichText: true);
  }

  testWidgets('item taps give immediate light feedback and ignore repeats', (
    WidgetTester tester,
  ) async {
    final Finder link = await pumpLink(tester, itemLink);
    await tester.tap(link);
    expect(haptics, <String>[light]);
    verify(() => repository.fetchItem(id: 1234)).called(1);

    await tester.pump(AppDurations.ms100);
    await tester.tap(link);
    await tester.pump(AppDurations.twoSeconds);
    expect(haptics, <String>[light]);
    verifyNever(() => repository.fetchItem(id: 1234));

    await tester.tap(link);
    expect(haptics, <String>[light, light]);
    verify(() => repository.fetchItem(id: 1234)).called(1);
    expect(externalLinks, isEmpty);
  });

  testWidgets('only repeated taps on the same item are throttled', (
    WidgetTester tester,
  ) async {
    await tester.tap(await pumpLink(tester, itemLink));
    await tester.tap(
      await pumpLink(tester, 'http://news.ycombinator.com/item?p=2&id=1234'),
    );
    await tester.tap(
      await pumpLink(tester, 'https://news.ycombinator.com/item?id=5678'),
    );

    expect(haptics, <String>[light, light]);
    verify(() => repository.fetchItem(id: 1234)).called(1);
    verify(() => repository.fetchItem(id: 5678)).called(1);
    verifyNoMoreInteractions(repository);
  });

  testWidgets('a slow item fetch blocks repeats until it finishes', (
    WidgetTester tester,
  ) async {
    final Completer<Item?> request = Completer<Item?>();
    when(
      () => repository.fetchItem(id: 1234),
    ).thenAnswer((_) => request.future);
    final Finder link = await pumpLink(tester, itemLink);
    await tester.tap(link);
    await tester.pump(AppDurations.threeSeconds);
    await tester.tap(link);
    expect(haptics, <String>[light]);
    verify(() => repository.fetchItem(id: 1234)).called(1);

    request.complete(null);
    await tester.pump();
    await tester.tap(link);
    expect(haptics, <String>[light, light]);
    verify(() => repository.fetchItem(id: 1234)).called(1);
  });

  testWidgets('search results still open once with haptics disabled', (
    WidgetTester tester,
  ) async {
    HapticFeedbackUtils.enabled = false;
    final Finder link = await pumpLink(tester, itemLink, searchQuery: 'item');
    await tester.tap(link);
    await tester.tap(link);
    expect(haptics, isEmpty);
    verify(() => repository.fetchItem(id: 1234)).called(1);
  });

  testWidgets('long press copies the link without consuming the next tap', (
    WidgetTester tester,
  ) async {
    final Finder link = await pumpLink(tester, itemLink);
    await tester.longPress(link);
    await tester.pumpAndSettle();
    expect(copiedText, itemLink);
    expect(haptics, <String>['HapticFeedbackType.selectionClick']);
    verifyNever(() => repository.fetchItem(id: 1234));

    await tester.tap(link);
    expect(haptics.last, light);
    verify(() => repository.fetchItem(id: 1234)).called(1);
  });

  testWidgets('external item links open on every tap without haptics', (
    WidgetTester tester,
  ) async {
    const String url = 'https://othernews.ycombinator.com/item?id=1234';
    final Finder link = await pumpLink(tester, url);
    await tester.tap(link);
    await tester.tap(link);
    await tester.pump();
    expect(externalLinks, <String>[url, url]);
    expect(haptics, isEmpty);
    verifyNever(() => repository.fetchItem(id: any(named: 'id')));
  });

  testWidgets('other HN pages and invalid item IDs skip item feedback', (
    WidgetTester tester,
  ) async {
    const List<String> links = <String>[
      'https://news.ycombinator.com/user?id=1234',
      'https://news.ycombinator.com/item?p=2',
      'https://news.ycombinator.com/item?id=1234xyz',
    ];
    for (final String url in links) {
      await tester.tap(await pumpLink(tester, url));
    }
    expect(externalLinks, links);
    expect(haptics, isEmpty);
    verifyNever(() => repository.fetchItem(id: any(named: 'id')));
  });
}
