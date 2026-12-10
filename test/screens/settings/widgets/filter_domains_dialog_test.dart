import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/settings/widgets/filter_domains_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../mocks/mocks.dart';

void main() {
  late FilterCubit filters;
  late List<String> storedDomains;

  setUp(() async {
    L10n.reset();
    storedDomains = <String>[];
    final MockPreferenceRepository repository = MockPreferenceRepository();
    when(() => repository.filterKeywords).thenAnswer((_) async => <String>[]);
    when(() => repository.filterDomains).thenAnswer((_) async => storedDomains);
    when(() => repository.updateFilterDomains(any())).thenAnswer((
      Invocation invocation,
    ) async {
      storedDomains = invocation.positionalArguments.single as List<String>;
    });
    filters = FilterCubit(preferenceRepository: repository);
    await filters.init();
  });

  tearDown(() async {
    await filters.close();
    L10n.reset();
  });

  Future<void> pumpDialog(
    WidgetTester tester, {
    Size size = const Size(390, 700),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (BuildContext context) => const FilterDomainsDialog(),
              ),
              child: const Text('Open domains'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<FilterCubit>.value(
        value: filters,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.text('Open domains'));
    await tester.pumpAndSettle();
  }

  Future<void> addDomain(WidgetTester tester, String input) async {
    await tester.tap(find.text('Add domain'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), input);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
  }

  testWidgets('adds a normalized URL, deduplicates it, and removes its chip', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);
    expect(
      find.text(
        'Stories from these domains and their subdomains will be hidden.',
      ),
      findsOneWidget,
    );
    await addDomain(tester, '  HTTPS://Example.COM/articles?ref=hacki  ');
    expect(find.widgetWithText(ActionChip, 'example.com'), findsOneWidget);
    expect(storedDomains, <String>['example.com']);

    await addDomain(tester, 'example.com');
    expect(find.widgetWithText(ActionChip, 'example.com'), findsOneWidget);
    expect(filters.state.domains, <String>{'example.com'});

    await tester.tap(find.widgetWithText(ActionChip, 'example.com'));
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
    expect(filters.state.domains, isEmpty);
    expect(storedDomains, isEmpty);
  });

  testWidgets('validates empty and invalid entries and accepts a correction', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);
    await tester.tap(find.text('Add domain'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid domain or website URL.'), findsOneWidget);
    expect(storedDomains, isEmpty);

    await tester.enterText(find.byType(TextField), 'not a domain');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid domain or website URL.'), findsOneWidget);
    expect(storedDomains, isEmpty);

    await tester.enterText(find.byType(TextField), 'news.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.widgetWithText(ActionChip, 'news.example.com'), findsOneWidget);
    expect(storedDomains, <String>['news.example.com']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel keeps the domain list unchanged and Okay closes it', (
    WidgetTester tester,
  ) async {
    filters.addDomain('example.com');
    await pumpDialog(tester);
    await tester.tap(find.text('Add domain'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'other.example');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(storedDomains, <String>['example.com']);

    await tester.tap(find.text('Okay'));
    await tester.pumpAndSettle();
    expect(find.byType(FilterDomainsDialog), findsNothing);
    expect(find.text('Open domains'), findsOneWidget);
    expect(storedDomains, <String>['example.com']);
  });

  testWidgets('a long domain list scrolls without hiding the dialog actions', (
    WidgetTester tester,
  ) async {
    for (int index = 0; index < 35; index++) {
      filters.addDomain('site$index.example.com');
    }
    await pumpDialog(tester, size: const Size(320, 568));
    final Finder lastChip = find.widgetWithText(
      ActionChip,
      'site34.example.com',
    );
    await tester.ensureVisible(lastChip);
    await tester.pumpAndSettle();
    await tester.tap(lastChip);
    await tester.pumpAndSettle();
    expect(filters.state.domains, isNot(contains('site34.example.com')));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Okay'));
    await tester.pumpAndSettle();
    expect(find.byType(FilterDomainsDialog), findsNothing);
  });
}
