import 'package:hacki/l10n/l10n.dart';

enum CommentsOrder {
  natural,
  newestFirst,
  oldestFirst;

  String get description => switch (this) {
    natural => 'modelCommentsOrderNatural'.i18n,
    newestFirst => 'modelCommentsOrderNewestFirst'.i18n,
    oldestFirst => 'modelCommentsOrderOldestFirst'.i18n,
  };

  @override
  String toString() => description;
}
