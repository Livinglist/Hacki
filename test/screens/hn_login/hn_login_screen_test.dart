import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart' as app;
import 'package:hacki/screens/hn_login/hn_login_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const String viewType = 'hacki/hn-login';
  const TargetPlatformVariant mobile = TargetPlatformVariant(<TargetPlatform>{
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  late Completer<String?> login;
  late Future<String?> result;
  late Element dialog;
  late int started;
  late int disposed;

  setUpAll(() {
    locator.registerSingleton<RouteObserver<ModalRoute<dynamic>>>(
      RouteObserver<ModalRoute<dynamic>>(),
    );
  });

  tearDownAll(() async {
    app.router.dispose();
    await locator.reset();
  });

  Finder getView() => find.byType(
    defaultTargetPlatform == TargetPlatform.iOS ? UiKitView : AndroidView,
  );

  Future<void> open(WidgetTester tester, {bool tablet = false}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = tablet ? const Size(820, 1180) : const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    login = Completer<String?>();
    started = 0;
    disposed = 0;
    final TestDefaultBinaryMessenger messenger =
        tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      MethodCall call,
    ) async {
      if (call.method == 'create') {
        final Map<Object?, Object?> args =
            call.arguments as Map<Object?, Object?>;
        expect(args['viewType'], viewType);
        expect(args['params'], isNull);
        final int id = args['id']! as int;
        messenger.setMockMethodCallHandler(MethodChannel('$viewType/$id'), (
          MethodCall method,
        ) async {
          expect(method.method, 'login');
          expect(method.arguments, isNull);
          started++;
          return login.future;
        });
        return defaultTargetPlatform == TargetPlatform.iOS ? null : id;
      }
      if (call.method == 'dispose') disposed++;
      return null;
    });

    final GoRoute home = app.router.configuration.routes
        .whereType<GoRoute>()
        .singleWhere((GoRoute route) => route.path == Paths.home.landing);
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(),
          routes: home.routes,
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => const SimpleDialog(title: Text('Log in')),
      ),
    );
    await tester.pumpAndSettle();
    dialog = tester.element(find.byType(SimpleDialog));
    result = HnLoginScreen.open(dialog);
    await tester.pumpAndSettle();
    expect(find.byType(HnLoginScreen), findsOneWidget);
    expect(getView(), findsOneWidget);
    expect(started, 1);
    if (tablet) {
      expect(router.state.uri.path, Paths.home.landing);
      expect(
        find.ancestor(
          of: find.byType(HnLoginScreen),
          matching: find.byType(BottomSheet),
        ),
        findsOneWidget,
      );
    } else {
      expect(router.state.uri.path, Paths.hnLogin.landing);
      expect(find.byType(BottomSheet), findsNothing);
    }
  }

  for (final bool tablet in <bool>[false, true]) {
    final String presentation = tablet ? 'tablet sheet' : 'phone route';

    testWidgets('$presentation returns only the private view session', (
      WidgetTester tester,
    ) async {
      await open(tester, tablet: tablet);
      login.complete('user=alice&session');
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(SimpleDialog)), same(dialog));
      expect(await result, 'user=alice&session');
      expect(disposed, 1);
    }, variant: mobile);

    testWidgets(
      '$presentation ignores a login that finishes during dismissal',
      (WidgetTester tester) async {
        await open(tester, tablet: tablet);
        await tester.tap(find.byType(CloseButton));
        await tester.pump();
        login.complete('user=alice&late');
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(SimpleDialog)), same(dialog));
        expect(await result, isNull);
        expect(disposed, 1);
      },
      variant: mobile,
    );
  }

  testWidgets('the web view reaches the bottom and keeps the side insets', (
    WidgetTester tester,
  ) async {
    tester.view.padding = const FakeViewPadding(
      left: 12,
      right: 12,
      bottom: 34,
    );
    addTearDown(tester.view.resetPadding);
    await open(tester);

    final Rect screen = tester.getRect(find.byType(Scaffold));
    final Rect webView = tester.getRect(getView());
    expect(webView.bottom, screen.bottom);
    expect(webView.left, screen.left + 12);
    expect(webView.right, screen.right - 12);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    login.complete(null);
    await tester.pump();
    expect(await result, isNull);
    expect(disposed, 1);
  }, variant: mobile);

  testWidgets('a failed login disposes the private web view', (
    WidgetTester tester,
  ) async {
    await open(tester);
    login.completeError(PlatformException(code: 'login_failed'));
    await tester.pumpAndSettle();
    expect(getView(), findsNothing);
    expect(find.text('Something went wrong...'), findsOneWidget);
    expect(disposed, 1);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  }, variant: mobile);

  testWidgets('unsupported profiles never fall back to the article browser', (
    WidgetTester tester,
  ) async {
    await open(tester);
    login.completeError(PlatformException(code: 'profile_unavailable'));
    await tester.pumpAndSettle();
    expect(getView(), findsNothing);
    expect(
      find.textContaining('Update Android System WebView'),
      findsOneWidget,
    );
    expect(disposed, 1);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });
}
