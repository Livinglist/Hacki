import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async => locator.reset());

  Future<PreferenceCubit> loadCubit() async {
    final PreferenceCubit cubit = PreferenceCubit(
      preferenceRepository: PreferenceRepository(),
    );
    await cubit.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    addTearDown(cubit.close);
    return cubit;
  }

  group('initial language migration', () {
    test('a fresh install stays on System after later launches', () async {
      final PreferenceCubit fresh = await loadCubit();
      expect(fresh.state.languageCode, isEmpty);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(const LanguagePreference().key), isTrue);
      expect(prefs.getString(const LanguagePreference().key), isEmpty);

      // Normal first-home startup persists this only after language migration.
      await prefs.setBool('tour', true);
      expect((await loadCubit()).state.languageCode, isEmpty);
    });

    for (final bool completed in <bool>[true, false]) {
      test(
        'an existing tour marker ($completed) defaults to English',
        () async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'tour': completed,
          });
          expect((await loadCubit()).state.languageCode, 'en');
          expect((await loadCubit()).state.languageCode, 'en');
        },
      );
    }

    test('existing settings also identify an older installation', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        const SkipButtonsPreference().key: false,
      });
      final PreferenceCubit legacy = await loadCubit();
      expect(legacy.state.languageCode, 'en');
      expect(legacy.state.areSkipButtonsEnabled, isFalse);
    });

    for (final String saved in <String>['', 'fr', 'en']) {
      test('preserves a saved language choice "$saved"', () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'tour': true,
          const LanguagePreference().key: saved,
        });
        expect((await loadCubit()).state.languageCode, saved);
      });
    }

    test(
      'upgraded users can select System and keep it after restart',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{'tour': true});
        final PreferenceCubit legacy = await loadCubit();
        expect(legacy.state.languageCode, 'en');
        legacy.update(const LanguagePreference());
        expect((await loadCubit()).state.languageCode, isEmpty);
      },
    );

    test(
      'startup language is present before asynchronous loading completes',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{'tour': true});
        final PreferenceRepository repository = PreferenceRepository();
        final String language = await repository.initializeLanguagePreference(
          preferenceKey: const LanguagePreference().key,
        );
        final PreferenceCubit cubit = PreferenceCubit(
          preferenceRepository: repository,
          initialLanguageCode: language,
        );
        addTearDown(cubit.close);
        expect(cubit.state.languageCode, 'en');
        await cubit.stream.firstWhere(
          (PreferenceState state) => state.status == Status.success,
        );
        expect(cubit.state.languageCode, 'en');
      },
    );
  });

  group('invalid saved preferences', () {
    test('falls back only for out-of-range options', () async {
      final Iterable<IntPreference> defaults = Preference.allPreferences
          .whereType<IntPreference>();
      for (final int index in <int>[-1, 999]) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          for (final IntPreference option in defaults) option.key: index,
          'tabOrder': 43210,
          const SkipButtonsPreference().key: false,
        });
        final PreferenceState restored = (await loadCubit()).state;
        expect(
          <String, int>{
            for (final IntPreference option
                in restored.preferences.whereType<IntPreference>())
              option.key: option.val,
          },
          <String, int>{
            for (final IntPreference option in defaults) option.key: option.val,
          },
        );
        expect(restored.tabs.first, StoryType.show);
        expect(restored.areSkipButtonsEnabled, isFalse);
      }
    });

    test('restores a usable text scale for the settings slider', () async {
      for (final double scale in <double>[0.8, 1.5, -1, 2, double.nan]) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          const TextScaleFactorPreference().key: scale,
        });
        final PreferenceState restored = (await loadCubit()).state;
        expect(
          restored.textScaleFactor,
          scale == 0.8 || scale == 1.5 ? scale : 1,
        );
      }
    });

    test(
      'recovers the legacy order when tab names have the wrong type',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'tabNames': 1234,
          'tabOrder': 43210,
        });
        final PreferenceState restored = (await loadCubit()).state;
        expect(restored.tabs, StoryType.defaultTabs.reversed);
        expect((await loadCubit()).state.tabs, restored.tabs);
      },
    );
  });

  group('tab order', () {
    test('migrates the old integer including an omitted leading Top', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'tabOrder': 4321,
      });
      final PreferenceCubit preferences = await loadCubit();
      expect(preferences.state.tabs, <StoryType>[
        StoryType.top,
        StoryType.show,
        StoryType.ask,
        StoryType.latest,
        StoryType.best,
      ]);

      preferences.update(
        TabOrderPreference.fromTabs(const <StoryType>[StoryType.bestComments]),
      );
      expect((await loadCubit()).state.tabs, <StoryType>[
        StoryType.bestComments,
      ]);
      preferences.restoreDefaultSettings();
      expect((await loadCubit()).state.tabs, StoryType.defaultTabs);
    });

    test(
      'preserves the selected tab count and order across launches',
      () async {
        final PreferenceCubit preferences = await loadCubit();
        expect(preferences.state.tabs, StoryType.defaultTabs);
        for (int count = 1; count <= StoryType.defaultTabs.length; count++) {
          final Iterable<StoryType> tabs = StoryType.values.reversed.take(
            count,
          );
          preferences.update(TabOrderPreference.fromTabs(tabs));
          final PreferenceState restored = (await loadCubit()).state;
          expect(restored.tabs, tabs);
          expect(
            restored.availableTabs,
            StoryType.values.where((StoryType tab) => !tabs.contains(tab)),
          );
        }
      },
    );

    test(
      'saves the available order independently and resets both lists',
      () async {
        final PreferenceCubit preferences = await loadCubit();
        final List<StoryType> initial = preferences.state.availableTabs;
        preferences.update(
          TabOrderPreference.fromTabs(
            preferences.state.tabs,
            availableTabs: initial.reversed,
          ),
        );
        final PreferenceCubit restored = await loadCubit();
        expect(restored.state.tabs, StoryType.defaultTabs);
        expect(restored.state.availableTabs, initial.reversed);

        restored.restoreDefaultSettings();
        final PreferenceState reset = (await loadCubit()).state;
        expect(reset.tabs, StoryType.defaultTabs);
        expect(reset.availableTabs, initial);
      },
    );

    test('keeps each known tab once and appends missing feeds', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'tabNames': 'pool,ask|classic,ask,unknown,classic,show',
      });
      final PreferenceState restored = (await loadCubit()).state;
      expect(restored.tabs, <StoryType>[StoryType.pool, StoryType.ask]);
      expect(restored.availableTabs.take(4), <StoryType>[
        StoryType.classic,
        StoryType.show,
        StoryType.top,
        StoryType.best,
      ]);
      expect(<StoryType>[
        ...restored.tabs,
        ...restored.availableTabs,
      ], unorderedEquals(StoryType.values));
    });

    test(
      'keeps saved tabs in order and replaces removed lists with defaults',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'tabNames': 'leaders,pool,topColors,top,highlights',
        });
        final PreferenceCubit preferences = await loadCubit();
        expect(preferences.state.tabs, <StoryType>[
          StoryType.pool,
          StoryType.top,
          StoryType.highlights,
          StoryType.best,
          StoryType.latest,
        ]);
      },
    );

    test('keeps five unique, known tabs from saved names', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        const TabOrderPreference().key: 'unknown,pool,pool,ask',
      });
      final PreferenceCubit preferences = await loadCubit();
      expect(preferences.state.tabs, <StoryType>[
        StoryType.pool,
        StoryType.ask,
        StoryType.top,
        StoryType.best,
        StoryType.latest,
      ]);

      preferences.update(TabOrderPreference.fromTabs(StoryType.values));
      expect(preferences.state.tabs, StoryType.defaultTabs);
    });
  });

  group('translation language', () {
    test('starts off independently of the app language', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        const LanguagePreference().key: 'fr',
      });
      final PreferenceCubit cubit = await loadCubit();

      expect(cubit.state.languageCode, 'fr');
      expect(cubit.state.translationLanguageCode, isEmpty);
    });

    test('persists a target and Off across launches', () async {
      final PreferenceCubit cubit = await loadCubit();
      cubit.update(const TranslationLanguagePreference(val: 'zh-Hans'));

      final PreferenceCubit restored = await loadCubit();
      expect(restored.state.translationLanguageCode, 'zh-Hans');

      restored.update(const TranslationLanguagePreference());
      expect((await loadCubit()).state.translationLanguageCode, isEmpty);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(const TranslationLanguagePreference().key),
        isEmpty,
      );
    });

    test('changing the app language leaves the target unchanged', () async {
      final PreferenceCubit cubit = await loadCubit();
      cubit
        ..update(const TranslationLanguagePreference(val: 'de'))
        ..update(const LanguagePreference(val: 'ja'));

      final PreferenceState restored = (await loadCubit()).state;
      expect(restored.languageCode, 'ja');
      expect(restored.translationLanguageCode, 'de');
    });

    test('restoring defaults disables translation', () async {
      final PreferenceCubit cubit = await loadCubit();
      cubit
        ..update(const TranslationLanguagePreference(val: 'es'))
        ..restoreDefaultSettings();

      expect(cubit.state.translationLanguageCode, isEmpty);
      expect((await loadCubit()).state.translationLanguageCode, isEmpty);
    });
  });

  group('automatic translation visibility', () {
    test('defaults on independently of target and app language', () async {
      expect(
        PreferenceState.init().shouldShowTranslationsAutomatically,
        isTrue,
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        const LanguagePreference().key: 'fr',
      });
      final PreferenceCubit cubit = await loadCubit();

      expect(cubit.state.shouldShowTranslationsAutomatically, isTrue);
      expect(cubit.state.translationLanguageCode, isEmpty);
      expect(cubit.state.languageCode, 'fr');
      expect(
        cubit.state.settingsPreferences
            .whereType<ShowTranslationsAutomaticallyPreference>(),
        isEmpty,
      );
    });

    test('persists off without changing the target or app language', () async {
      final PreferenceCubit cubit = await loadCubit();
      cubit
        ..update(const TranslationLanguagePreference(val: 'zh-Hans'))
        ..update(const LanguagePreference(val: 'ja'))
        ..update(const ShowTranslationsAutomaticallyPreference(val: false));

      final PreferenceState restored = (await loadCubit()).state;
      expect(restored.shouldShowTranslationsAutomatically, isFalse);
      expect(restored.translationLanguageCode, 'zh-Hans');
      expect(restored.languageCode, 'ja');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(const ShowTranslationsAutomaticallyPreference().key),
        isFalse,
      );
    });

    test(
      'target and app language changes preserve visibility choice',
      () async {
        final PreferenceCubit cubit = await loadCubit();
        cubit
          ..update(const ShowTranslationsAutomaticallyPreference(val: false))
          ..update(const TranslationLanguagePreference(val: 'de'))
          ..update(const LanguagePreference(val: 'ja'));
        expect(cubit.state.shouldShowTranslationsAutomatically, isFalse);

        cubit.update(const TranslationLanguagePreference());
        final PreferenceState restored = (await loadCubit()).state;
        expect(restored.shouldShowTranslationsAutomatically, isFalse);
        expect(restored.translationLanguageCode, isEmpty);
        expect(restored.languageCode, 'ja');
      },
    );

    test('restoring defaults turns automatic visibility back on', () async {
      final PreferenceCubit cubit = await loadCubit();
      cubit
        ..update(const ShowTranslationsAutomaticallyPreference(val: false))
        ..update(const TranslationLanguagePreference(val: 'es'))
        ..update(const LanguagePreference(val: 'ja'))
        ..restoreDefaultSettings();

      expect(cubit.state.shouldShowTranslationsAutomatically, isTrue);
      final PreferenceState restored = (await loadCubit()).state;
      expect(restored.shouldShowTranslationsAutomatically, isTrue);
      expect(restored.translationLanguageCode, isEmpty);
      expect(restored.languageCode, isEmpty);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(const ShowTranslationsAutomaticallyPreference().key),
        isTrue,
      );
    });
  });

  test('persists order and visibility across preference reloads', () async {
    final PreferenceCubit original = await loadCubit();
    final List<ItemMenuAction> order = ItemMenuAction.values.reversed.toList();
    original
      ..updateItemMenuActions(order)
      ..setItemMenuActionEnabled(ItemMenuAction.share, enabled: false);

    final PreferenceCubit restored = await loadCubit();

    expect(restored.state.itemMenuActions, order);
    expect(
      restored.state.enabledItemMenuActions,
      isNot(contains(ItemMenuAction.share)),
    );
    expect(restored.state.enabledItemMenuActions.first, order.first);
  });

  test(
    'history stays available without skip buttons after reloading',
    () async {
      final PreferenceCubit original = await loadCubit();
      original
        ..update(const SkipButtonsPreference(val: false))
        ..update(const HistoryButtonsPreference(val: true));

      final PreferenceState restored = (await loadCubit()).state;

      expect(restored.areSkipButtonsEnabled, isFalse);
      expect(restored.isOn(const HistoryButtonsPreference()), isTrue);
      expect(
        const HistoryButtonsPreference().dependencyErrorMessage(
          restored.preferences,
        ),
        isNull,
      );
      expect(restored.areHistoryButtonsCombined, isFalse);
      expect(restored.areHistoryButtonsSeparate, isTrue);
      expect(restored.isOn(const CombineHistoryButtonsPreference()), isFalse);
    },
  );

  test('menu reset restores every action and the default order', () async {
    final PreferenceCubit cubit = await loadCubit();
    cubit
      ..updateItemMenuActions(ItemMenuAction.values.reversed.toList())
      ..setItemMenuActionEnabled(ItemMenuAction.share, enabled: false)
      ..resetItemMenuActions();

    expect(cubit.state.itemMenuActions, ItemMenuAction.values);
    expect(cubit.state.enabledItemMenuActions, ItemMenuAction.values);
    expect(
      (await loadCubit()).state.enabledItemMenuActions,
      ItemMenuAction.values,
    );
  });

  test('restoring all settings also restores the item menu', () async {
    final PreferenceCubit cubit = await loadCubit();
    cubit
      ..setItemMenuActionEnabled(ItemMenuAction.share, enabled: false)
      ..restoreDefaultSettings();

    expect(cubit.state.itemMenuActions, ItemMenuAction.values);
    expect(cubit.state.enabledItemMenuActions, ItemMenuAction.values);
  });
}
