import 'package:hacki/l10n/l10n.dart';

enum HackerNewsDataSource {
  api,
  web;

  String get description => switch (this) {
    api => 'modelHackerNewsDataSourceApi'.i18n,
    web => 'modelHackerNewsDataSourceWeb'.i18n,
  };
}
