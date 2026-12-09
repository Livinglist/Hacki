import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/filter/filter_cubit.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late PreferenceRepository repository;
  late FilterCubit cubit;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'filterKeywords': <String>['keyword'],
    });
    preferences = await SharedPreferences.getInstance();
    repository = PreferenceRepository(
      prefs: Future<SharedPreferences>.value(preferences),
    );
    cubit = FilterCubit(preferenceRepository: repository);
    await cubit.stream.firstWhere(
      (FilterState state) => state.keywords.contains('keyword'),
    );
  });

  tearDown(() async {
    await cubit.close();
  });

  test('existing keyword preferences start with no domain filters', () async {
    expect(cubit.state.domains, isEmpty);
    expect(await repository.filterDomains, isEmpty);
    expect(cubit.state.keywords, <String>{'keyword'});
  });

  test(
    'normalizes and deduplicates domains without changing keywords',
    () async {
      expect(cubit.addDomain(' HTTPS://EXAMPLE.COM/article '), isTrue);
      expect(cubit.addDomain('example.com'), isTrue);
      expect(cubit.state.domains, <String>{'example.com'});
      expect(cubit.state.keywords, <String>{'keyword'});

      await pumpEventQueue();
      expect(preferences.getStringList('filterDomains'), <String>[
        'example.com',
      ]);
      expect(await repository.filterKeywords, <String>['keyword']);
    },
  );

  test('invalid input does not add or persist a filter', () async {
    final FilterState original = cubit.state;
    expect(cubit.addDomain('not a domain'), isFalse);
    expect(cubit.state, original);
    await pumpEventQueue();
    expect(preferences.containsKey('filterDomains'), isFalse);
  });

  test('added and removed domain filters survive reopening', () async {
    cubit
      ..addDomain('example.com')
      ..addDomain('other.com')
      ..removeDomain('example.com');
    await pumpEventQueue();
    await cubit.close();

    cubit = FilterCubit(preferenceRepository: repository);
    await cubit.stream.firstWhere(
      (FilterState state) => state.domains.contains('other.com'),
    );
    expect(cubit.state.domains, <String>{'other.com'});
    expect(cubit.state.filtersUrl('https://other.com/story'), isTrue);
    expect(cubit.state.filtersUrl('https://example.com/story'), isFalse);
    expect(cubit.state.keywords, <String>{'keyword'});
  });

  test('keyword changes preserve domain filters', () {
    cubit
      ..addDomain('example.com')
      ..addKeyword('another')
      ..removeKeyword('keyword');

    expect(cubit.state.keywords, <String>{'another'});
    expect(cubit.state.domains, <String>{'example.com'});
  });
}
