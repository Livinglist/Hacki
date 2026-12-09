import 'package:flutter/widgets.dart';

/// Refreshes context-free translations once when the app's locale changes.
/// Place this above the app's Navigator through MaterialApp.builder so routes,
/// dialogs and const descendants refresh without replacing their elements.
class LocaleListener extends StatefulWidget {
  const LocaleListener({required this.child, super.key});

  final Widget child;

  @override
  State<LocaleListener> createState() => _LocaleListenerState();
}

class _LocaleListenerState extends State<LocaleListener> {
  Locale? _locale;
  bool _refreshScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Locale locale = Localizations.localeOf(context);
    final Locale? previous = _locale;
    _locale = locale;
    if (previous == null || previous == locale || _refreshScheduled) return;

    _refreshScheduled = true;
    // Wait until the current build finishes before marking the existing tree
    // dirty. Refreshing elements retains their State, controllers and routes.
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _refreshScheduled = false;
      if (!mounted) return;
      void refresh(Element element) {
        element
          ..markNeedsBuild()
          ..visitChildElements(refresh);
      }

      context.visitChildElements(refresh);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
