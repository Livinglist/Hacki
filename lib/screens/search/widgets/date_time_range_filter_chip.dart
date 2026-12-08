import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class DateTimeRangeFilterChip extends StatelessWidget {
  const DateTimeRangeFilterChip({
    required this.filter,
    required this.initialStartDate,
    required this.initialEndDate,
    required this.onDateTimeRangeUpdated,
    required this.onDateTimeRangeRemoved,
    super.key,
  });

  final DateTimeRangeFilter? filter;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;
  final void Function(DateTime, DateTime) onDateTimeRangeUpdated;
  final VoidCallback onDateTimeRangeRemoved;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return CustomChip(
      onSelected: (bool value) {
        showDateRangePicker(
          context: context,
          firstDate: DateTime.now().subtract(const Duration(days: 20 * 365)),
          lastDate: DateTime.now(),
          initialDateRange: initialStartDate != null && initialEndDate != null
              ? DateTimeRange(start: initialStartDate!, end: initialEndDate!)
              : null,
        ).then((DateTimeRange? range) {
          if (range != null) {
            onDateTimeRangeUpdated(range.start, range.end);
          } else {
            onDateTimeRangeRemoved();
          }
        });
      },
      selected: filter != null,
      label: _label(context),
    );
  }

  String _label(BuildContext context) {
    final DateTime? start = filter?.startTime;
    final DateTime? end = filter?.endTime;
    if (start == null && end == null) {
      return 'screenDateRange'.i18n;
    } else if (start == end) {
      return L10n.current.screenDateFrom(_formatDateTime(start, context));
    } else {
      return L10n.current.screenDateFromTo(
        _formatDateTime(start, context),
        _formatDateTime(end, context),
      );
    }
  }

  static String _formatDateTime(DateTime? dateTime, BuildContext context) {
    if (dateTime == null) return '';

    return DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(dateTime);
  }
}
