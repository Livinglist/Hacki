import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Preferences extends Mock implements SharedPreferences {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const String language = 'languagePreference';

  test('ignores only the settings whose stored types are wrong', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      language: 1,
      'tabOrder': '4321',
      'tabNames': 1234,
      'showDead': 'false',
      'appTextScaleFactor': true,
      'font': 2,
    });
    final PreferenceRepository repository = PreferenceRepository();

    expect(
      await repository.initializeLanguagePreference(preferenceKey: language),
      'en',
    );
    expect(await repository.getString(language), 'en');
    expect(await repository.getInt('tabOrder'), isNull);
    expect(await repository.getString('tabNames'), isNull);
    expect(await repository.getBool('showDead'), isNull);
    expect(await repository.getDouble('appTextScaleFactor'), isNull);
    expect(await repository.getInt('font'), 2);
  });

  test('skips malformed home settings and preserves valid IDs', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'downloadTimestamp': 'unknown',
      'filterKeywords': false,
      'filterDomains': <String>['example.com'],
      'blocklist': 'deleted',
      'pinnedStoriesIds': <String>['42', 'invalid', '17'],
      'unreadCommentsIds': <String>['bad', '23'],
      'lastReadStoryId': true,
    });
    final PreferenceRepository repository = PreferenceRepository();

    expect(await repository.getDownloadTimestamp(), isNull);
    expect(await repository.filterKeywords, isEmpty);
    expect(await repository.filterDomains, <String>['example.com']);
    expect(await repository.blocklist, isEmpty);
    expect(await repository.pinnedItemsIds, <int>[42, 17]);
    expect(await repository.unreadCommentsIds, <int>[23]);
    expect(await repository.lastReadStoryId, isNull);
  });

  test('unavailable preferences allow startup with defaults', () async {
    final PreferenceRepository repository = PreferenceRepository(
      prefs: Future<SharedPreferences>.error(PlatformException(code: 'read')),
    );
    expect(
      await repository.initializeLanguagePreference(preferenceKey: language),
      isEmpty,
    );
    expect(await repository.getInt('font'), isNull);
    expect(await repository.getString('tabNames'), isNull);
    expect(await repository.getDownloadTimestamp(), isNull);
    expect(await repository.filterKeywords, isEmpty);
    expect(await repository.pinnedItemsIds, isEmpty);
  });

  test('failed migration writes keep the chosen language in memory', () async {
    final _Preferences prefs = _Preferences();
    when(prefs.getKeys).thenReturn(<String>{'tour', 'font'});
    when(() => prefs.get('font')).thenReturn(3);
    when(
      () => prefs.setString(any(), any()),
    ).thenThrow(PlatformException(code: 'write'));
    final PreferenceRepository repository = PreferenceRepository(
      prefs: Future<SharedPreferences>.value(prefs),
    );

    expect(
      await repository.initializeLanguagePreference(preferenceKey: language),
      'en',
    );
    repository.setString('tabNames', 'show,ask,latest,best,top');
    expect(await repository.getInt('font'), 3);
    verify(() => prefs.setString(language, 'en')).called(1);
    verify(() => prefs.setString('tabNames', any())).called(1);
  });
}
