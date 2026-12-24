import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/cubits/cubits.dart';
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

void main() {
  late _ReviewRequestCubit reviews;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{'tour': true});
    PackageInfo.setMockInitialValues(
      appName: 'Hacki',
      packageName: 'com.jiaqifeng.hacki',
      version: '6.0.0',
      buildNumber: '600',
      buildSignature: '',
    );
    reviews = _ReviewRequestCubit();
    when(() => reviews.state).thenReturn(ReviewRequestState.init());
    when(() => reviews.feelingLucky).thenReturn(false);
  });

  Future<void> launch(WidgetTester tester, {String path = '/'}) async {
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
        child: FeatureDiscovery(
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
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

  testWidgets('the review request waits for release notes to close', (
    WidgetTester tester,
  ) async {
    when(() => reviews.feelingLucky).thenReturn(true);
    await launch(tester);
    expect(find.text('What’s new in Hacki 6.0.0'), findsOneWidget);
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
    await launch(tester, path: '/item');
    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangelogScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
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
