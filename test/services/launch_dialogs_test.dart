import 'dart:async';
import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/changelog/changelog_screen.dart';
import 'package:hacki/screens/home/widgets/review_request_bottom_sheet.dart';
import 'package:hacki/screens/widgets/release_notes_dialog.dart';
import 'package:hacki/services/dialog_proxy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReviewRequestCubit extends MockCubit<ReviewRequestState>
    implements ReviewRequestCubit {}

class _ChangelogBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    expect(key, 'assets/changelog.json');
    const String data = r'''
      [
        {"tag":"v7.1.0","publishedAt":null,"notes":"## Added\n\n- An upcoming change."},
        {"tag":"v7.0.0","publishedAt":"2026-09-01T00:00:00Z","notes":"Previous change."}
      ]
    ''';
    return ByteData.sublistView(utf8.encode(data));
  }
}

void main() {
  late _ReviewRequestCubit reviews;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{'tour': true});
    reviews = _ReviewRequestCubit();
    when(() => reviews.state).thenReturn(ReviewRequestState.init());
    when(() => reviews.feelingLucky).thenReturn(false);
  });

  Future<GoRouter> launch(
    WidgetTester tester, {
    String path = '/',
    String version = '6.0.0',
    AssetBundle? bundle,
  }) async {
    PackageInfo.setMockInitialValues(
      appName: 'Hacki',
      packageName: 'com.jiaqifeng.hacki',
      version: version,
      buildNumber: '600',
      buildSignature: '',
    );
    final GlobalKey<NavigatorState> key = GlobalKey<NavigatorState>();
    final GoRouter router = GoRouter(
      navigatorKey: key,
      initialLocation: path,
      routes: <RouteBase>[
        for (final String location in <String>['/', '/item'])
          GoRoute(
            path: location,
            builder: (_, _) => Scaffold(body: Text(location)),
          ),
        GoRoute(
          path: Paths.changelog.landing,
          builder: (_, _) => const ChangelogScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        DialogProxy.showLaunchDialogs(
          key.currentContext!,
          preferences: PreferenceRepository(),
        ),
      );
    });
    await tester.pumpWidget(
      BlocProvider<ReviewRequestCubit>.value(
        value: reviews,
        child: DefaultAssetBundle(
          bundle: bundle ?? rootBundle,
          child: FeatureDiscovery(
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('a fresh install sees only the welcome prompt', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await launch(tester);
    expect(find.text('Welcome to Hacki!'), findsOneWidget);
    expect(find.byType(ReleaseNotesDialog), findsNothing);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('the popup and history share the unreleased notes', (
    WidgetTester tester,
  ) async {
    await launch(tester, version: '7.1.0', bundle: _ChangelogBundle());
    const String note = 'An upcoming change.';
    expect(find.text('What’s new in Hacki v7.1.0'), findsOneWidget);
    expect(find.text('Added', findRichText: true), findsOneWidget);
    expect(find.text(note, findRichText: true), findsOneWidget);
    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Oldest first'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('v7.1.0')).dy,
      lessThan(tester.getTopLeft(find.text('v7.0.0')).dy),
    );
    expect(find.text('Unreleased'), findsNothing);
    expect(find.text(note, findRichText: true), findsOneWidget);
  });

  testWidgets('the dialog renders Markdown for a draft with a bare tag', (
    WidgetTester tester,
  ) async {
    final ChangelogEntry entry = ChangelogEntry.fromJson(<String, dynamic>{
      'tag': '7.1.0',
      'publishedAt': null,
      'notes':
          '## Added\n\n'
          '- **Stories**\n'
          '- *Comments*\n'
          '- `code`\n'
          '- [Details](https://github.com/Livinglist/Hacki)',
    });
    await tester.pumpWidget(
      MaterialApp(home: ReleaseNotesDialog(entry: entry)),
    );

    TextSpan span(String label) {
      final RichText text = tester.widget<RichText>(
        find.text(label, findRichText: true),
      );
      return text.text.getSpanForPosition(const TextPosition(offset: 0))!
          as TextSpan;
    }

    final ThemeData theme = Theme.of(
      tester.element(find.byType(ReleaseNotesDialog)),
    );
    expect(find.text('What’s new in Hacki v7.1.0'), findsOneWidget);
    expect(span('Added').style?.fontWeight, FontWeight.bold);
    expect(span('Added').style?.color, theme.textTheme.titleMedium?.color);
    expect(span('Stories').style?.fontWeight, FontWeight.bold);
    expect(span('Stories').style?.color, theme.textTheme.bodyMedium?.color);
    expect(span('Comments').style?.fontStyle, FontStyle.italic);
    expect(span('code').style?.fontFamily, 'monospace');
    expect(span('Details').style?.color, theme.colorScheme.primary);
    expect(span('Details').style?.decoration, TextDecoration.underline);
    expect(span('Details').recognizer, isNotNull);
  });

  testWidgets('a published version uses its own Markdown', (
    WidgetTester tester,
  ) async {
    await launch(tester, version: '3.8.2');
    expect(find.text('What’s new in Hacki v3.8.2'), findsOneWidget);
    expect(
      find.text('Bump Flutter version to 3.47.7', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('a missing version never shows notes for another release', (
    WidgetTester tester,
  ) async {
    await launch(tester, version: '9.9.9-test');
    expect(find.byType(ReleaseNotesDialog), findsNothing);
    expect(find.text('/'), findsOneWidget);
  });

  testWidgets('the review request waits for release notes to close', (
    WidgetTester tester,
  ) async {
    when(() => reviews.feelingLucky).thenReturn(true);
    await launch(tester);
    expect(find.text('What’s new in Hacki v6.0.0'), findsOneWidget);
    expect(find.byType(ReviewRequestBottomSheet), findsNothing);
    verifyNever(() => reviews.markAsShown());
    await tester.tap(find.text('Okay'));
    await tester.pumpAndSettle();
    expect(find.byType(ReleaseNotesDialog), findsNothing);
    expect(find.byType(ReviewRequestBottomSheet), findsOneWidget);
    verify(() => reviews.markAsShown()).called(1);
  });

  testWidgets('Changelog precedes Okay and delays the review until Back', (
    WidgetTester tester,
  ) async {
    when(() => reviews.feelingLucky).thenReturn(true);
    await launch(tester);
    final Finder changelog = find.widgetWithText(TextButton, 'Changelog');
    final Finder okay = find.widgetWithText(TextButton, 'Okay');
    expect(
      tester.getTopRight(changelog).dx,
      lessThanOrEqualTo(tester.getTopLeft(okay).dx),
    );

    await tester.tap(changelog);
    await tester.pumpAndSettle();
    expect(find.byType(ReleaseNotesDialog), findsNothing);
    expect(find.byType(ChangelogScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Changelog'), findsOneWidget);
    expect(find.byType(ReviewRequestBottomSheet), findsNothing);
    verifyNever(() => reviews.markAsShown());

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ChangelogScreen), findsNothing);
    expect(find.byType(ReviewRequestBottomSheet), findsOneWidget);
    verify(() => reviews.markAsShown()).called(1);
  });

  testWidgets('Back from the changelog returns to the linked item', (
    WidgetTester tester,
  ) async {
    when(() => reviews.feelingLucky).thenReturn(true);
    const String link = '/item?id=42';
    final GoRouter router = await launch(tester, path: link);
    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/changelog');
    expect(find.byType(ChangelogScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), link);
    expect(find.text('/item'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(ReviewRequestBottomSheet), findsNothing);
    verifyNever(() => reviews.markAsShown());
  });

  testWidgets('dismissing notes returns to the linked item', (
    WidgetTester tester,
  ) async {
    when(() => reviews.feelingLucky).thenReturn(true);
    await launch(tester, path: '/item');
    expect(find.byType(ReleaseNotesDialog), findsOneWidget);
    await tester.tap(find.text('Okay'));
    await tester.pumpAndSettle();
    expect(find.text('/item'), findsOneWidget);
    verifyNever(() => reviews.markAsShown());
    expect(find.byType(AlertDialog), findsNothing);
  });
}
