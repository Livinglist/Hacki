import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Checks vouch storage across accounts, restarts and malformed entries.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('vouches persist separately from flags and other accounts', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flags_alice': <String>['42'],
    });
    final PreferenceRepository prefs = PreferenceRepository();
    expect(await prefs.vouchedItemIds('alice'), isEmpty);
    await prefs.updateVouchedItemIds('alice', <int>{12, 21});
    await prefs.updateVouchedItemIds('bob', <int>{21});

    final PreferenceRepository restored = PreferenceRepository();
    expect(await restored.vouchedItemIds('alice'), <int>{12, 21});
    await restored.updateVouchedItemIds('alice', <int>{});
    expect(await prefs.vouchedItemIds('alice'), isEmpty);
    expect(await prefs.vouchedItemIds('bob'), <int>{21});
    expect(await prefs.flaggedItemIds('alice'), <int>{42});
  });

  test('ignores duplicate and malformed saved IDs', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'vouches_alice': <String>['42', 'invalid', '42'],
    });
    expect(await PreferenceRepository().vouchedItemIds('alice'), <int>{42});
  });
}
