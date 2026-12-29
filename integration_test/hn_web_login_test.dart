import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show CookieManager, WebUri;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/hn_login/hn_login_screen.dart';
import 'package:integration_test/integration_test.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Exercises normal HN session verification without saving real credentials.
class _DiscardingPreferences extends Fake implements PreferenceRepository {
  /// Checks that web login passes no password and discards the session.
  @override
  Future<void> setAuth({
    required String username,
    required String cookie,
    String? password,
  }) async {
    expect(password == null, isTrue);
  }
}

/// Verifies an interactive login and cookie cleanup on a phone or tablet.
void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Run with --dart-define=HN_INTERACTIVE_LOGIN=true and sign in on the
  // device, including any CAPTCHA. Never provide credentials as test flags.
  testWidgets(
    'web login returns a verified HN session and clears the browser cookie',
    (WidgetTester tester) async {
      final WebUri home = WebUri(Constants.hackerNewsHomepageLink);
      final CookieManager browser = CookieManager.instance();
      // Inspect only cookie presence so failures never print a live session.
      Future<bool> hasSession() async =>
          await browser.getCookie(url: home, name: 'user') != null;
      if (await hasSession()) {
        fail('Run this test with a clean in-app browser profile.');
      }

      final GoRouter router = GoRouter(
        routes: <RouteBase>[
          GoRoute(path: '/', builder: (_, _) => const Scaffold()),
          GoRoute(
            path: Paths.hnLogin.landing,
            pageBuilder: (_, GoRouterState state) => MaterialPage<String>(
              key: state.pageKey,
              fullscreenDialog: true,
              child: HnLoginScreen(state.extra! as HnLoginScreenArgs),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      locator.registerSingleton<Logger>(Logger(level: Level.off));
      addTearDown(locator.unregister<Logger>);
      // Allow real taps and keyboard input for this test, then restore the
      // binding so subsequent tests keep their usual input and frame timing.
      final LiveTestWidgetsFlutterBindingFramePolicy policy =
          binding.framePolicy;
      final bool propagate = binding.shouldPropagateDevicePointerEvents;
      addTearDown(() {
        binding
          ..framePolicy = policy
          ..shouldPropagateDevicePointerEvents = propagate;
      });
      binding
        ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive
        ..shouldPropagateDevicePointerEvents = true;

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      final Future<String?> result = HnLoginScreen.open(
        tester.element(find.byType(Scaffold)),
        cookieManager: browser,
      );
      await tester.pumpAndSettle();
      expect(find.byType(WebViewWidget), findsOneWidget);
      final String? cookie = await result.timeout(const Duration(minutes: 5));
      if (cookie == null) fail('The login screen did not return a session.');
      expect(find.byType(HnLoginScreen), findsNothing);
      expect(await hasSession(), isFalse);

      final AuthRepository auth = AuthRepository(
        preferenceRepository: _DiscardingPreferences(),
      );
      final String? account = await auth.loginWithCookie(cookie);
      // Assert only on booleans so failures cannot expose account details.
      expect(account?.isNotEmpty, isTrue);
    },
    skip: !const bool.fromEnvironment('HN_INTERACTIVE_LOGIN'),
  );
}
