import 'package:hacki/l10n/l10n.dart';

enum CommentsOrder {
  natural,
  newestFirst,
  oldestFirst;

  String get description => switch (this) {
    natural => 'Natural'.i18n,
    newestFirst => 'Newest first'.i18n,
    oldestFirst => 'Oldest first'.i18n,
  };

  @override
  String toString() => description;
}
