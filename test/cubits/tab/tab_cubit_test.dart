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
  late PreferenceCubit preferences;
  late TabCubit cubit;

  setUp(() async {
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    cubit = TabCubit(preferenceCubit: preferences);
  });

  tearDown(() async {
    await cubit.close();
    await preferences.close();
    await locator.reset();
  });

  test('available-only changes sync in both directions and reset', () async {
    final TabState initial = cubit.state;
    final Future<TabState> changed = cubit.stream.first;
    preferences.update(
      TabOrderPreference.fromTabs(
        initial.tabs,
        availableTabs: initial.availableTabs.reversed,
      ),
    );
    expect((await changed).availableTabs, initial.availableTabs.reversed);

    cubit.reorder(initial.tabs.length + 1, initial.rows.length - 1);
    expect(cubit.state.tabs, initial.tabs);
    expect(cubit.state.availableTabs, <StoryType>[
      ...initial.availableTabs.reversed.skip(1),
      initial.availableTabs.last,
    ]);
    expect(TabState.fromPreferences(preferences.state), cubit.state);

    cubit.reset();
    expect(cubit.state, initial);
    expect(TabState.fromPreferences(preferences.state), initial);
  });

  test('a current tab can return to any available slot and move back', () {
    final TabState initial = cubit.state;
    final int target = initial.tabs.length + 2;
    cubit.reorder(1, target);
    expect(cubit.state.availableTabs, <StoryType>[
      ...initial.availableTabs.take(2),
      StoryType.best,
      ...initial.availableTabs.skip(2),
    ]);
    expect(cubit.state.tabs, hasLength(4));
    cubit.reorder(target, 1);
    expect(cubit.state, initial);
  });

  test('a drop at the full divider takes the final home slot', () {
    final TabState initial = cubit.state;
    final int divider = initial.tabs.length;
    cubit.reorder(divider + 2, divider);
    expect(cubit.state.tabs, <StoryType>[
      ...initial.tabs.take(divider - 1),
      initial.availableTabs[1],
    ]);
    expect(cubit.state.availableTabs, <StoryType>[
      initial.tabs.last,
      initial.availableTabs.first,
      ...initial.availableTabs.skip(2),
    ]);
    expect(TabState.fromPreferences(preferences.state), cubit.state);
  });
}
