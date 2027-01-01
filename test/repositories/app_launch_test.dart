import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String?> launch(String version, {String build = '1'}) {
    PackageInfo.setMockInitialValues(
      appName: 'Hacki',
      packageName: 'com.jiaqifeng.hacki',
      version: version,
      buildNumber: build,
      buildSignature: '',
    );
    return PreferenceRepository().recordAppLaunch();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('skips the initial version even after onboarding', () async {
    final PreferenceRepository preferences = PreferenceRepository();
    await preferences.initializeLanguagePreference(preferenceKey: 'language');
    expect(await launch('6.0.0'), isNull);
    preferences.markTourAsCompleted();
    expect(await launch('6.0.0', build: '2'), isNull);
  });

  test(
    'offers notes once per version even without a home screen visit',
    () async {
      expect(await launch('5.0.0'), isNull);
      expect(await launch('6.0.0'), '6.0.0');
      expect(await launch('6.0.0'), isNull);
      expect(await launch('6.0.1'), '6.0.1');
      expect(await launch('6.0.0'), isNull);
    },
  );

  test('reset only reopens the current version once', () async {
    expect(await launch('6.0.0'), isNull);
    final PreferenceRepository preferences = PreferenceRepository();
    await preferences.resetChangelogDialog();
    expect(await launch('6.0.0'), '6.0.0');
    expect(await launch('6.0.0'), isNull);
    expect(await preferences.hasSeenTour, isNull);

    expect(await launch('6.0.1'), '6.0.1');
    await preferences.resetChangelogDialog();
    expect(await launch('6.0.1'), '6.0.1');
    expect(await launch('6.0.0'), isNull);
  });

  for (final bool tour in <bool>[true, false]) {
    test('recognizes legacy installs with tour set to $tour', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{'tour': tour});
      expect(await launch('6.0.0'), '6.0.0');
      expect(await launch('6.0.0'), isNull);
      expect(await PreferenceRepository().hasSeenTour, tour);
    });
  }
}
