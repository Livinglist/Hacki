import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/repositories/remote_config_repository.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

class _MockStorage extends Mock implements Storage {}

class _MockRepository extends Mock implements RemoteConfigRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const RemoteConfigState initial = RemoteConfigState.init();
  final Map<String, String> defaults = <String, String>{
    'athingComtrSelector': initial.athingComtrSelector,
    'commentTextSelector': initial.commentTextSelector,
    'commentHeadSelector': initial.commentHeadSelector,
    'commentAgeSelector': initial.commentAgeSelector,
    'commentIndentSelector': initial.commentIndentSelector,
    'storySelector': initial.storySelector,
    'widgetStorySelector': initial.widgetStorySelector,
    'subtextSelector': initial.subtextSelector,
    'titlelineSelector': initial.titlelineSelector,
    'pointSelector': initial.pointSelector,
    'userSelector': initial.userSelector,
    'ageSelector': initial.ageSelector,
    'cmtCountSelector': initial.cmtCountSelector,
    'moreLinkSelector': initial.moreLinkSelector,
    'moreLinkPrimarySelector': initial.moreLinkPrimarySelector,
    'userFallbackSelector': initial.userFallbackSelector,
    'ageFallbackSelector': initial.ageFallbackSelector,
    'listCommentSelector': initial.listCommentSelector,
    'listCommentTextSelector': initial.listCommentTextSelector,
    'listCommentParentSelector': initial.listCommentParentSelector,
    'listCommentAgeSelector': initial.listCommentAgeSelector,
    'listCommentAuthorSelector': initial.listCommentAuthorSelector,
    'favoriteSelector': initial.favoriteSelector,
    'loginLinkSelector': initial.loginLinkSelector,
    'commentHeaderSelector': initial.commentHeaderSelector,
    'deadMarker': initial.deadMarker,
    'flagLinkSelector': initial.flagLinkSelector,
    'formSelector': initial.formSelector,
    'hiddenInputSelector': initial.hiddenInputSelector,
  };

  group('Hacker News selectors', () {
    for (final String name in <String>['remote-config', 'remote-config-dev']) {
      test('$name.json contains a complete, valid configuration', () {
        final String source = File('assets/$name.json').readAsStringSync();
        final Map<String, dynamic> json =
            jsonDecode(source) as Map<String, dynamic>;

        expect(json.keys, unorderedEquals(defaults.keys));
        expect(RemoteConfigState.fromJson(json).data, json);
      });
    }

    test('the built-in defaults are valid without the assets', () {
      expect(RemoteConfigState.fromJson(defaults).data, defaults);
    });

    test('rejects invalid or unsupported selectors before a page is read', () {
      for (final Object? value in <Object?>[
        null,
        1,
        false,
        <String>[],
        '',
        '  ',
        'div[',
        'a >',
        '.item,',
        'a:unknown .child',
        'a { color: red }',
        'a' * 513,
      ]) {
        expect(
          () => RemoteConfigState.fromJson(<String, dynamic>{
            ...defaults,
            'storySelector': value,
          }),
          throwsFormatException,
          reason: 'storySelector = $value',
        );
      }
    });

    test(
      'keeps dead markers literal and ignores keys from future versions',
      () {
        final RemoteConfigState config =
            RemoteConfigState.fromJson(<String, dynamic>{
              ...defaults,
              'deadMarker': '[removed by moderator]',
              'futureOption': true,
            });

        expect(config.deadMarker, '[removed by moderator]');
        expect(config.data, isNot(contains('futureOption')));
      },
    );
  });

  group('RemoteConfigCubit', () {
    const MethodChannel channel = MethodChannel('hacki/story_widget');
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> widgetUpdates;
    late _MockStorage storage;
    late _MockRepository repository;
    late Completer<Map<String, dynamic>> response;

    setUp(() {
      locator.registerSingleton<Logger>(MockLogger());
      widgetUpdates = <String>[];
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        expect(call.method, 'updateStorySelector');
        widgetUpdates.add(call.arguments as String);
        return null;
      });
      storage = _MockStorage();
      when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
      HydratedBloc.storage = storage;
      repository = _MockRepository();
      response = Completer<Map<String, dynamic>>();
      when(
        () => repository.fetchRemoteConfig(),
      ).thenAnswer((_) => response.future);
    });

    tearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
      await locator.reset();
    });

    RemoteConfigCubit buildCubit({Map<String, dynamic>? cached}) {
      when(() => storage.read(any())).thenReturn(cached);
      final RemoteConfigCubit cubit = RemoteConfigCubit(
        remoteConfigRepository: repository,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    test('hydrates older selectors and fills new keys from defaults', () async {
      final RemoteConfigCubit cubit = buildCubit(
        cached: <String, dynamic>{'storySelector': '.cached'},
      );
      expect(cubit.state.storySelector, '.cached');
      expect(cubit.state.loginLinkSelector, initial.loginLinkSelector);

      response.completeError(const SocketException('offline'));
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.storySelector, '.cached');
      expect(widgetUpdates, isEmpty);
    });

    test('discards corrupt cached data and persists a valid refresh', () async {
      final RemoteConfigCubit cubit = buildCubit(
        cached: <String, dynamic>{'storySelector': '.stale', 'ageSelector': 1},
      );
      expect(cubit.state, initial);

      final Map<String, dynamic> config = <String, dynamic>{
        ...defaults,
        'storySelector': '.new',
        'widgetStorySelector': '.widget-row',
      };
      response.complete(config);
      await cubit.stream.first;

      expect(cubit.state.storySelector, '.new');
      verify(() => storage.write(any(), config)).called(1);
      expect(widgetUpdates, <String>['.widget-row']);
      config['storySelector'] = '.changed';
      expect(cubit.state.storySelector, '.new');
    });

    final Map<String, Map<String, dynamic>> invalidConfigs =
        <String, Map<String, dynamic>>{
          'missing keys': <String, dynamic>{'storySelector': '.partial'},
          'malformed CSS': <String, dynamic>{...defaults, 'formSelector': '['},
          'a widget regex': <String, dynamic>{
            ...defaults,
            'widgetStorySelector': 'tr[class~="athing"]',
          },
          'a blank marker': <String, dynamic>{...defaults, 'deadMarker': ' '},
        };
    for (final MapEntry<String, Map<String, dynamic>> entry
        in invalidConfigs.entries) {
      test('rejects the whole update for ${entry.key}', () async {
        final RemoteConfigCubit cubit = buildCubit(
          cached: <String, dynamic>{'storySelector': '.cached'},
        );
        final RemoteConfigState original = cubit.state;
        clearInteractions(storage);
        response.complete(entry.value);
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state, same(original));
        expect(widgetUpdates, isEmpty);
        verifyNever(() => storage.write(any(), any<dynamic>()));
      });
    }

    test('shares the validated selector with the iOS widget', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final RemoteConfigCubit cubit = buildCubit();
      response.complete(<String, dynamic>{
        ...defaults,
        'widgetStorySelector': '.updated',
      });
      await cubit.stream.first;

      expect(widgetUpdates, <String>['.updated']);
    });

    test('skips the widget channel on desktop', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final RemoteConfigCubit cubit = buildCubit();
      response.complete(defaults);
      await cubit.stream.first;

      expect(cubit.state.storySelector, initial.storySelector);
      expect(widgetUpdates, isEmpty);
    });

    test('ignores a response after the cubit closes', () async {
      final RemoteConfigCubit cubit = buildCubit();
      await cubit.close();
      response.complete(<String, dynamic>{
        ...defaults,
        'storySelector': '.late',
      });
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state, initial);
      expect(widgetUpdates, isEmpty);
    });
  });
}
