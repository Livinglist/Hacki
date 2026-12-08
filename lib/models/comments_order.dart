import 'package:hacki/l10n/l10n.dart';

enum CommentsOrder {
  natural,
  newestFirst,
  oldestFirst;

  String get description => switch (this) {
    natural => L10n.current.modelCommentsOrderNatural,
    newestFirst => L10n.current.modelCommentsOrderNewestFirst,
    oldestFirst => L10n.current.modelCommentsOrderOldestFirst,
  };

  @override
  String toString() => description;
}
