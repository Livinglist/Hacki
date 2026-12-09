import 'package:hacki/extensions/date_time_extension.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:intl/intl.dart';

enum DateDisplayFormat {
  timeAgo,
  yMd,
  yMEd,
  yMMMd,
  yMMMEd;

  String get description {
    final DateTime exampleDate = DateTime.now().subtract(
      const Duration(days: 5),
    );
    return switch (this) {
      timeAgo => exampleDate.toTimeAgoString(),
      yMd || yMEd || yMMMd || yMMMEd => () {
        final String defaultLocale = L10n.current.localeName;
        final DateFormat formatter = DateFormat(name, defaultLocale).add_Hm();
        return formatter.format(exampleDate);
      }(),
    };
  }

  String convertToString(int timestamp) {
    final bool isTimeAgo = this == timeAgo;

    final String cacheKey = '${L10n.current.localeName}:$name:$timestamp';
    if (!isTimeAgo && _cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    int updatedTimeStamp = timestamp;
    if (updatedTimeStamp < 9999999999) {
      updatedTimeStamp = updatedTimeStamp * 1000;
    }

    final DateTime date = DateTime.fromMillisecondsSinceEpoch(updatedTimeStamp);

    if (isTimeAgo) {
      return date.toTimeAgoString();
    } else {
      final String defaultLocale = L10n.current.localeName;
      final DateFormat formatter = DateFormat(name, defaultLocale).add_Hm();
      final String dateString = formatter.format(date);
      _cache[cacheKey] = dateString;
      return dateString;
    }
  }

  static void clearCache() => _cache.clear();

  static Map<String, String> _cache = <String, String>{};
}
