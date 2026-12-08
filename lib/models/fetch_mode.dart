import 'package:hacki/l10n/l10n.dart';

enum FetchMode {
  lazy,
  eager;

  String get description => switch (this) {
    lazy => 'modelFetchModeLazy'.i18n,
    eager => 'modelFetchModeEager'.i18n,
  };

  @override
  String toString() => description;
}
