import 'package:hacki/l10n/l10n.dart';

enum HackerNewsDataSource {
  api,
  web;

  String get description => switch (this) {
    api => L10n.current.modelHackerNewsDataSourceApi,
    web => L10n.current.modelHackerNewsDataSourceWeb,
  };
}
