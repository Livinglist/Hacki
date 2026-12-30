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

class HnLoginScreenArgs {
  HnLoginScreenArgs._(this._cookies);

  final CookieManager _cookies;
  Future<void>? _dismissed;
}

/// Lets Hacker News handle the password and any CAPTCHA in its own login form.
class HnLoginScreen extends StatefulWidget {
  const HnLoginScreen(this.args, {super.key});

  final HnLoginScreenArgs args;
  static const String routeName = 'hn-login';
  static final WebUri _home = WebUri(Constants.hackerNewsHomepageLink);

  /// Returns a session for Hacki to verify, or null if login was cancelled.
  static Future<String?> open(
    BuildContext context, {
    CookieManager? cookieManager,
  }) async {
    final HnLoginScreenArgs args = HnLoginScreenArgs._(
      cookieManager ?? CookieManager.instance(),
    );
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

  // WebKit can also return cookies from parent domains. Older Android WebViews
  // report only the name and value for cookies applicable to this URL.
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

  // The native web view shares its cookie store with article views.
  static Future<void> _clearSession(CookieManager cookies) async {
    final Cookie? cookie = await _session(cookies);
    if (cookie == null) return;

    await cookies.deleteCookie(url: _home, name: 'user', domain: cookie.domain);
    if (await _session(cookies) != null) {
      throw Exception('Unable to clear the Hacker News session.');
    }
  }

  @override
  State<HnLoginScreen> createState() => _HnLoginScreenState();
}

class _HnLoginScreenState extends State<HnLoginScreen> {
  WebViewController? webViewController;
  bool hasFailed = false;

  @override
  void initState() {
    super.initState();
    startLogin();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.args._dismissed ??= ModalRoute.of<String>(context)?.completed;
  }

  bool isHackerNews(String url) {
    final Uri? uri = Uri.tryParse(url);
    return uri?.scheme == 'https' && uri?.authority == HnLoginScreen._home.host;
  }

  Future<void> startLogin() async {
    try {
      await HnLoginScreen._clearSession(widget.args._cookies);
      if (!mounted) return;
      final WebViewController controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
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

  void failLogin() {
    if (mounted) setState(() => hasFailed = true);
  }

  Future<void> onPageFinished(String url) async {
    if (!isHackerNews(url) || !mounted || hasFailed) return;
    try {
      // The login form and CAPTCHA also fire this callback. Wait for the
      // native cookie store so HttpOnly sessions work without page scripts.
      final Cookie? cookie = await HnLoginScreen._session(widget.args._cookies);
      final Object? value = cookie?.value;
      if (value is! String || value.isEmpty) return;
      if (!mounted || hasFailed || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      context.pop('user=$value');
    } on Exception {
      failLogin();
    }
  }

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
