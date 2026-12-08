import 'package:hacki/l10n/l10n.dart';

enum FetchMode {
  lazy,
  eager;

  String get description => switch (this) {
    lazy => L10n.current.modelFetchModeLazy,
    eager => L10n.current.modelFetchModeEager,
  };

  @override
  String toString() => description;
}
