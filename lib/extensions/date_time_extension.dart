import 'package:hacki/l10n/l10n.dart';

extension DateTimeExtension on DateTime {
  String toTimeAgoString({bool shouldUseAbbreviations = false}) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(this);
    if (diff.inDays > 365) {
      return '{count, plural, one{1 year ago} other{{count} '
              'years ago}}'
          .i18nWith(<String, Object>{'count': now.year - year});
    } else if (diff.inDays > 30) {
      int gap = now.month - month;
      if (gap <= 0) gap = now.month + 12 - month;
      return '{count, plural, one{1 month ago} other{{count} '
              'months ago}}'
          .i18nWith(<String, Object>{'count': gap});
    } else if (diff.inDays >= 1 && diff.inHours > 24) {
      return '{count, plural, one{1 day ago} other{{count} '
              'days ago}}'
          .i18nWith(<String, Object>{'count': diff.inDays});
    } else if (diff.inHours >= 1) {
      return shouldUseAbbreviations
          ? '{count} hr ago'.i18nWith(<String, Object>{'count': diff.inHours})
          : '{count, plural, one{1 hour ago} other{{count} '
                    'hours ago}}'
                .i18nWith(<String, Object>{'count': diff.inHours});
    } else if (diff.inMinutes >= 1) {
      return shouldUseAbbreviations
          ? '{count} min ago'.i18nWith(<String, Object>{
              'count': diff.inMinutes,
            })
          : '{count, plural, one{1 minute ago} other{{count} '
                    'minutes ago}}'
                .i18nWith(<String, Object>{'count': diff.inMinutes});
    } else if (diff.inSeconds >= 1) {
      return shouldUseAbbreviations
          ? '{count} sec ago'.i18nWith(<String, Object>{
              'count': diff.inSeconds,
            })
          : '{count, plural, one{1 second ago} other{{count} '
                    'seconds ago}}'
                .i18nWith(<String, Object>{'count': diff.inSeconds});
    }
    return 'just now'.i18n;
  }
}
