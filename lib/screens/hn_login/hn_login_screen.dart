import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';

/// Lets Hacker News handle the password and any CAPTCHA in its own login form.
class HnLoginScreen extends StatefulWidget {
  const HnLoginScreen({super.key});

  static const String routeName = 'hn-login';

  /// Returns a session for Hacki to verify, or null if login was cancelled.
  static Future<String?> open(BuildContext context) {
    final DeviceScreenType deviceType = getDeviceType(
      MediaQuery.sizeOf(context),
    );
    if (deviceType == DeviceScreenType.tablet ||
        deviceType == DeviceScreenType.desktop) {
      return showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (BuildContext context) => SizedBox(
          height: MediaQuery.sizeOf(context).height - Dimens.pt120,
          child: const HnLoginScreen(),
        ),
      );
    }
    return context.push<String>(Paths.hnLogin.landing);
  }

  @override
  State<HnLoginScreen> createState() => _HnLoginScreenState();
}

enum _LoginError { profileUnavailable, failed }

class _HnLoginScreenState extends State<HnLoginScreen> {
  static const String viewType = 'hacki/hn-login';
  _LoginError? loginError;

  Future<void> startLogin(int viewId) async {
    // Only this view's private store can supply the HttpOnly cookie. The
    // article browser's cookie must never be read, replaced or cleared here.
    _LoginError failure = _LoginError.failed;
    try {
      final String? cookie = await MethodChannel(
        '$viewType/$viewId',
      ).invokeMethod<String>('login');
      // Back or a sheet dismissal can race the last page load.
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (cookie != null && cookie.startsWith('user=') && cookie.length > 5) {
        context.pop(cookie);
        return;
      }
    } on PlatformException catch (error) {
      if (error.code == 'profile_unavailable') {
        failure = _LoginError.profileUnavailable;
      }
    } on MissingPluginException {
      // A missing private view must not fall back to the shared browser.
    }
    if (mounted) setState(() => loginError = failure);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => context.pop()),
        title: Text(
          Uri.parse(Constants.hackerNewsHomepageLink).host,
          style: const TextStyle(fontSize: TextDimens.pt14),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: loginError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(Dimens.pt24),
                  child: Text(
                    loginError == _LoginError.profileUnavailable
                        ? 'Update Android System WebView to log in without '
                                  'affecting your in-app browser session.'
                              .i18n
                        : 'Something went wrong...'.i18n,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : switch (defaultTargetPlatform) {
                TargetPlatform.iOS => UiKitView(
                  viewType: viewType,
                  onPlatformViewCreated: startLogin,
                ),
                TargetPlatform.android => AndroidView(
                  viewType: viewType,
                  onPlatformViewCreated: startLogin,
                ),
                _ => Center(child: Text('Something went wrong...'.i18n)),
              },
      ),
    );
  }
}
