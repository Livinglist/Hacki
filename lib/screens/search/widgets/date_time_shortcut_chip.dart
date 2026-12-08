import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/search/widgets/date_time_range_filter_chip.dart';
import 'package:hacki/screens/widgets/widgets.dart' show CustomChip;
import 'package:material_ui/material_ui.dart';

typedef Calculator = DateTime Function(DateTime);

/// A set of chips that perform addition or subtraction on the date selected
/// by [DateTimeRangeFilterChip]
class DateTimeShortcutChip extends StatelessWidget {
  const DateTimeShortcutChip({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    required String label,
    required Calculator calculator,
    super.key,
  }) : _label = label,
       _shortcut = null,
       _calculator = calculator;

  DateTimeShortcutChip.dayBefore({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 0,
       _calculator = ((DateTime date) =>
           date.subtract(const Duration(hours: 24)));

  DateTimeShortcutChip.dayAfter({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 1,
       _calculator = ((DateTime date) => date.add(const Duration(hours: 24)));

  DateTimeShortcutChip.weekBefore({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 2,
       _calculator = ((DateTime date) =>
           date.subtract(const Duration(days: 7)));

  DateTimeShortcutChip.weekAfter({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 3,
       _calculator = ((DateTime date) => date.add(const Duration(days: 7)));

  DateTimeShortcutChip.monthBefore({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 4,
       _calculator = ((DateTime date) =>
           date.subtract(const Duration(days: 30)));

  DateTimeShortcutChip.monthAfter({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 5,
       _calculator = ((DateTime date) => date.add(const Duration(days: 30)));

  DateTimeShortcutChip.yearAfter({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 6,
       _calculator = ((DateTime date) => date.add(const Duration(days: 365)));

  DateTimeShortcutChip.yearBefore({
    required this.onDateTimeRangeUpdated,
    required this.startDate,
    required this.endDate,
    super.key,
  }) : _label = null,
       _shortcut = 7,
       _calculator = ((DateTime date) =>
           date.subtract(const Duration(days: 365)));

  final void Function(DateTime, DateTime) onDateTimeRangeUpdated;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? _label;
  final int? _shortcut;

  String _localizedLabel(BuildContext context) => switch (_shortcut) {
    0 => context.l10n.screenDayBefore,
    1 => context.l10n.screenDayAfter,
    2 => context.l10n.screenWeekBefore,
    3 => context.l10n.screenWeekAfter,
    4 => context.l10n.screenMonthBefore,
    5 => context.l10n.screenMonthAfter,
    6 => context.l10n.screenYearAfter,
    7 => context.l10n.screenYearBefore,
    _ => _label ?? '',
  };
  final Calculator _calculator;

  @override
  Widget build(BuildContext context) {
    return CustomChip(
      onSelected: (bool value) {
        if (startDate == null || endDate == null) return;
        final DateTime updatedStartDate = _calculator(startDate!);
        final DateTime updatedEndDate = _calculator(endDate!);
        onDateTimeRangeUpdated(updatedStartDate, updatedEndDate);
      },
      selected: false,
      label: _localizedLabel(context),
    );
  }
}
