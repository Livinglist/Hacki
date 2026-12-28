import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show Cookie, CookieManager, WebUri;
import 'package:hacki/config/constants.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Lets Hacker News handle the password and any CAPTCHA in its own login form.
class HnLoginScreen extends StatefulWidget {
  const HnLoginScreen._(this._cookies);

  final CookieManager _cookies;
  static final WebUri _home = WebUri(Constants.hackerNewsHomepageLink);

  /// Returns a session for Hacki to verify, or null if login was cancelled.
  static Future<String?> open(
    BuildContext context, {
    CookieManager? cookieManager,
  }) async {
    final CookieManager cookies = cookieManager ?? CookieManager.instance();
    final MaterialPageRoute<String> route = MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (_) => HnLoginScreen._(cookies),
    );
    await Navigator.of(context).push<String>(route);
    // Wait for the platform view to close before cleaning up on cancellation.
    final String? session = await route.completed;
    try {
      await _clearSession(cookies);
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
  WebViewController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  bool _isHackerNews(String url) {
    final Uri? uri = Uri.tryParse(url);
    return uri?.scheme == 'https' && uri?.authority == HnLoginScreen._home.host;
  }

  Future<void> _start() async {
    try {
      await HnLoginScreen._clearSession(widget._cookies);
      if (!mounted) return;
      final WebViewController controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) =>
              !request.isMainFrame || _isHackerNews(request.url)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageStarted: (String url) {
            // Android skips navigation requests for form submissions.
            if (!_isHackerNews(url)) _fail();
          },
          onPageFinished: _onPageFinished,
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame ?? false) _fail();
          },
        ),
      );
      if (!mounted) return;
      await controller.loadRequest(HnLoginScreen._home.resolve('login'));
      if (mounted) setState(() => _controller = controller);
    } on Exception {
      _fail();
    }
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  Future<void> _onPageFinished(String url) async {
    if (!_isHackerNews(url) || !mounted || _failed) return;
    try {
      // The login form and CAPTCHA also fire this callback. Wait for the
      // native cookie store so HttpOnly sessions work without page scripts.
      final Cookie? cookie = await HnLoginScreen._session(widget._cookies);
      final Object? value = cookie?.value;
      if (value is! String || value.isEmpty) return;
      if (!mounted || _failed || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      Navigator.of(context).pop('user=$value');
    } on Exception {
      _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          HnLoginScreen._home.host,
          style: const TextStyle(fontSize: TextDimens.pt14),
        ),
      ),
      body: SafeArea(
        child: _failed
            ? Center(child: Text('Something went wrong...'.i18n))
            : _controller == null
            ? const Center(child: CircularProgressIndicator())
            : WebViewWidget(controller: _controller!),
      ),
    );
  }
}
