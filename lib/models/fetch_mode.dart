import 'package:hacki/l10n/l10n.dart';

enum FetchMode {
  lazy,
  eager;

  String get description => switch (this) {
    lazy => 'Lazy'.i18n,
    eager => 'Eager'.i18n,
  };

  @override
  String toString() => description;
}
