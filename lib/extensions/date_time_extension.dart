import 'package:hacki/l10n/l10n.dart';

extension DateTimeExtension on DateTime {
  String toTimeAgoString({bool shouldUseAbbreviations = false}) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(this);
    if (diff.inDays > 365) {
      return L10n.current.modelYearsAgo(now.year - year);
    } else if (diff.inDays > 30) {
      int gap = now.month - month;
      if (gap <= 0) gap = now.month + 12 - month;
      return L10n.current.modelMonthsAgo(gap);
    } else if (diff.inDays >= 1 && diff.inHours > 24) {
      return L10n.current.modelDaysAgo(diff.inDays);
    } else if (diff.inHours >= 1) {
      return shouldUseAbbreviations
          ? L10n.current.modelHoursAgoShort(diff.inHours)
          : L10n.current.modelHoursAgo(diff.inHours);
    } else if (diff.inMinutes >= 1) {
      return shouldUseAbbreviations
          ? L10n.current.modelMinutesAgoShort(diff.inMinutes)
          : L10n.current.modelMinutesAgo(diff.inMinutes);
    } else if (diff.inSeconds >= 1) {
      return shouldUseAbbreviations
          ? L10n.current.modelSecondsAgoShort(diff.inSeconds)
          : L10n.current.modelSecondsAgo(diff.inSeconds);
    }
    return L10n.current.modelJustNow;
  }
}
