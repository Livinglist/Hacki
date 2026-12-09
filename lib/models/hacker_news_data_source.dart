import 'package:hacki/l10n/l10n.dart';

enum HackerNewsDataSource {
  api,
  web;

  String get description => switch (this) {
    api => 'API'.i18n,
    web => 'Web'.i18n,
  };
}
