import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/hn_selectors.dart';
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
  group('Hacker News selectors', () {
    for (final String name in <String>['remote-config', 'remote-config-dev']) {
      test('$name.json contains a complete, valid configuration', () {
        final String source = File('assets/$name.json').readAsStringSync();
        final Map<String, dynamic> json =
            jsonDecode(source) as Map<String, dynamic>;

        expect(json.keys, unorderedEquals(HnSelectors.defaults.keys));
        expect(HnSelectors.fromJson(json).data, json);
      });
    }

    test('the built-in defaults are valid without the assets', () {
      expect(
        HnSelectors.fromJson(HnSelectors.defaults).data,
        HnSelectors.defaults,
      );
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
          () => HnSelectors.fromJson(<String, dynamic>{
            ...HnSelectors.defaults,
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
        final HnSelectors config = HnSelectors.fromJson(<String, dynamic>{
          ...HnSelectors.defaults,
          'deadMarker': '[removed by moderator]',
          'futureOption': true,
        });

        expect(config.deadMarker, '[removed by moderator]');
        expect(config.data, isNot(contains('futureOption')));
      },
    );
  });

  group('RemoteConfigCubit', () {
    late List<String> widgetUpdates;
    late _MockStorage storage;
    late _MockRepository repository;
    late Completer<Map<String, dynamic>> response;

    setUp(() {
      locator.registerSingleton<Logger>(MockLogger());
      widgetUpdates = <String>[];
      storage = _MockStorage();
      when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
      HydratedBloc.storage = storage;
      repository = _MockRepository();
      response = Completer<Map<String, dynamic>>();
      when(
        () => repository.fetchRemoteConfig(),
      ).thenAnswer((_) => response.future);
    });

    tearDown(locator.reset);

    RemoteConfigCubit buildCubit({Map<String, dynamic>? cached}) {
      when(() => storage.read(any())).thenReturn(cached);
      final RemoteConfigCubit cubit = RemoteConfigCubit(
        remoteConfigRepository: repository,
        updateWidgetSelector: (String selector) async =>
            widgetUpdates.add(selector),
      );
      addTearDown(cubit.close);
      return cubit;
    }

    test('hydrates older selectors and fills new keys from defaults', () async {
      final RemoteConfigCubit cubit = buildCubit(
        cached: <String, dynamic>{'storySelector': '.cached'},
      );
      expect(cubit.state.storySelector, '.cached');
      expect(
        cubit.state.loginLinkSelector,
        const RemoteConfigState.init().loginLinkSelector,
      );

      response.completeError(const SocketException('offline'));
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.storySelector, '.cached');
    });

    test('discards corrupt cached data and persists a valid refresh', () async {
      final RemoteConfigCubit cubit = buildCubit(
        cached: <String, dynamic>{'storySelector': '.stale', 'ageSelector': 1},
      );
      expect(cubit.state, const RemoteConfigState.init());

      final Map<String, dynamic> config = <String, dynamic>{
        ...HnSelectors.defaults,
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
          'malformed CSS': <String, dynamic>{
            ...HnSelectors.defaults,
            'formSelector': '[',
          },
          'a widget regex': <String, dynamic>{
            ...HnSelectors.defaults,
            'widgetStorySelector': 'tr[class~="athing"]',
          },
          'a blank marker': <String, dynamic>{
            ...HnSelectors.defaults,
            'deadMarker': ' ',
          },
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

    test('ignores a response after the cubit closes', () async {
      final RemoteConfigCubit cubit = buildCubit();
      await cubit.close();
      response.complete(<String, dynamic>{
        ...HnSelectors.defaults,
        'storySelector': '.late',
      });
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state, const RemoteConfigState.init());
    });
  });
}
