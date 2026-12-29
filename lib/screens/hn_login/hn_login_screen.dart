import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show Cookie, CookieManager, WebUri;
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// State shared by [HnLoginScreen.open] and the page or sheet it presents.
class HnLoginScreenArgs {
  /// Binds a single login attempt to the store used for final cleanup.
  HnLoginScreenArgs._(this._cookies);

  /// The cookie store used to read and clear the session.
  final CookieManager _cookies;

  /// Completes when the closing animation has removed the web view.
  ///
  /// Remains null until the screen has an enclosing route.
  Future<void>? _dismissed;
}

/// Lets Hacker News handle the password and any CAPTCHA in its own login form.
class HnLoginScreen extends StatefulWidget {
  /// Displays the form for an attempt created by [open].
  const HnLoginScreen(this.args, {super.key});

  /// The state for this login attempt, retained by [open] through dismissal.
  final HnLoginScreenArgs args;

  /// The relative route used for full-screen login on phones.
  static const String routeName = 'hn-login';

  /// The origin for login and the root URL used to look up the session.
  static final WebUri _home = WebUri(Constants.hackerNewsHomepageLink);

  /// Opens the Hacker News form and returns its user cookie for verification.
  ///
  /// By default the web view shares its cookie store with Hacki's article
  /// browser. Hacki clears the matching session before loading the form and
  /// again after dismissal, even if the user cancels. Tests can supply their
  /// own store through [cookieManager].
  ///
  /// Returns null on cancellation or if cleanup fails.
  static Future<String?> open(
    BuildContext context, {
    CookieManager? cookieManager,
  }) async {
    final HnLoginScreenArgs args = HnLoginScreenArgs._(
      cookieManager ?? CookieManager.instance(),
    );
    // Keep the original dialog underneath the sheet on wider layouts.
    final DeviceScreenType deviceType = getDeviceType(
      MediaQuery.sizeOf(context),
    );
    final String? session;
    if (deviceType == DeviceScreenType.tablet ||
        deviceType == DeviceScreenType.desktop) {
      session = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (BuildContext context) => SizedBox(
          height: MediaQuery.sizeOf(context).height - Dimens.pt120,
          child: HnLoginScreen(args),
        ),
      );
    } else {
      session = await context.push<String>(Paths.hnLogin.landing, extra: args);
    }
    // Both presentations return before the closing animation finishes.
    // Wait for the web view to leave the tree before clearing its cookie.
    await args._dismissed;
    try {
      await _clearSession(args._cookies);
      return session;
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Something went wrong...'.i18n)));
      }
      return null;
    }
  }

  /// The root `user` cookie for Hacker News, if available.
  ///
  /// WebKit can also return cookies from parent domains. Older Android WebViews
  /// report only the name and value for cookies applicable to this URL.
  static Future<Cookie?> _session(CookieManager cookies) async {
    final List<Cookie> candidates = await cookies.getCookies(url: _home);
    for (final Cookie cookie in candidates) {
      final String? domain = cookie.domain;
      if (cookie.name == 'user' &&
          (cookie.path ?? '/') == '/' &&
          (domain == null ||
              domain == _home.host ||
              domain == '.${_home.host}')) {
        return cookie;
      }
    }
    return null;
  }

  /// Removes the matching session and checks that it is gone.
  ///
  /// Throws if the store still returns a session, since an old cookie could
  /// otherwise be mistaken for a successful login.
  static Future<void> _clearSession(CookieManager cookies) async {
    final Cookie? cookie = await _session(cookies);
    if (cookie == null) return;

    await cookies.deleteCookie(url: _home, name: 'user', domain: cookie.domain);
    if (await _session(cookies) != null) {
      throw Exception('Unable to clear the Hacker News session.');
    }
  }

  /// Gives each attempt a fresh controller and navigation callbacks.
  @override
  State<HnLoginScreen> createState() => _HnLoginScreenState();
}

class _HnLoginScreenState extends State<HnLoginScreen> {
  /// The controller to display once the initial login request has started.
  WebViewController? webViewController;

  /// Whether to show an error and ignore further page completions.
  bool hasFailed = false;

  /// Starts login once so a rebuild cannot clear a newly issued cookie.
  @override
  void initState() {
    super.initState();
    startLogin();
  }

  /// Captures the route's completion once its context is available.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.args._dismissed ??= ModalRoute.of<String>(context)?.completed;
  }

  /// Whether [url] uses HTTPS and the exact Hacker News authority.
  bool isHackerNews(String url) {
    final Uri? uri = Uri.tryParse(url);
    return uri?.scheme == 'https' && uri?.authority == HnLoginScreen._home.host;
  }

  /// Clears any previous session before loading the Hacker News login form.
  ///
  /// If cleanup fails, the form stays closed to avoid reusing a stale session.
  Future<void> startLogin() async {
    try {
      await HnLoginScreen._clearSession(widget.args._cookies);
      if (!mounted) return;
      final WebViewController controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          // A CAPTCHA may load frames from a different origin.
          onNavigationRequest: (NavigationRequest request) =>
              !request.isMainFrame || isHackerNews(request.url)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageStarted: (String url) {
            // Android skips navigation requests for form submissions.
            if (!isHackerNews(url)) failLogin();
          },
          onPageFinished: onPageFinished,
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame ?? false) failLogin();
          },
        ),
      );
      if (!mounted) return;
      await controller.loadRequest(HnLoginScreen._home.resolve('login'));
      if (mounted) setState(() => webViewController = controller);
    } on Exception {
      failLogin();
    }
  }

  /// Shows an error if the screen is still mounted.
  void failLogin() {
    if (mounted) setState(() => hasFailed = true);
  }

  /// Returns the cookie to [HnLoginScreen.open] once Hacker News supplies it.
  Future<void> onPageFinished(String url) async {
    if (!isHackerNews(url) || !mounted || hasFailed) return;
    try {
      // The login form and CAPTCHA also fire this callback. Wait for the
      // native cookie store so HttpOnly sessions work without page scripts.
      final Cookie? cookie = await HnLoginScreen._session(widget.args._cookies);
      final Object? value = cookie?.value;
      if (value is! String || value.isEmpty) return;
      // A late cookie lookup after cancellation could pop the login dialog.
      if (!mounted || hasFailed || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      context.pop('user=$value');
    } on Exception {
      failLogin();
    }
  }

  /// Keeps the close button available during loading and after an error.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => context.pop()),
        title: Text(
          HnLoginScreen._home.host,
          style: const TextStyle(fontSize: TextDimens.pt14),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: hasFailed
            ? Center(child: Text('Something went wrong...'.i18n))
            : webViewController == null
            ? const Center(child: CircularProgressIndicator())
            : WebViewWidget(controller: webViewController!),
      ),
    );
  }
}
