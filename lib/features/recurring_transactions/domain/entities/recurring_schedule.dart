import 'dart:math';

import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';

extension RecurringSchedule on RecurringRule {
  /// The occurrence after [date].
  ///
  /// Always later than [date]: an interval below 1, which older versions of
  /// the form let through, counts as 1. Otherwise a caller that steps until it
  /// has caught up with today would never finish.
  DateTime occurrenceAfter(DateTime date) {
    final step = max(1, interval);
    switch (frequency) {
      case Frequency.daily:
        return date.addDays(step);
      case Frequency.weekly:
        return date.addDays(7 * step);
      case Frequency.monthly:
        final month = DateTime(date.year, date.month + step);
        return _onDay(date, month, dayOfMonth ?? startDate.day);
      case Frequency.yearly:
        final month = DateTime(date.year + step, date.month);
        // From the start date, so a 29 February rule returns to the 29th in
        // the next leap year instead of staying on the 28th.
        return _onDay(
          date,
          month,
          date.month == startDate.month ? startDate.day : date.day,
        );
    }
  }

  /// The first day on or after [date] that fits the chosen day of the week or
  /// month. The steps after it keep to that day.
  DateTime firstOccurrenceFrom(DateTime date) {
    switch (frequency) {
      case Frequency.weekly when dayOfWeek != null:
        return date.addDays((dayOfWeek! - date.weekday) % 7);
      case Frequency.monthly when dayOfMonth != null:
        final sameMonth = _onDay(date, date, dayOfMonth!);
        return sameMonth.isBefore(date)
            ? _onDay(date, DateTime(date.year, date.month + 1), dayOfMonth!)
            : sameMonth;
      case _:
        return date;
    }
  }

  /// Whether the rule still runs on [date], given how often it already ran.
  /// The end date is the last day on which it does, whatever the time.
  bool runsOn(DateTime date, int alreadyGenerated) =>
      switch (endConditionType) {
        EndConditionType.never => true,
        EndConditionType.afterOccurrences =>
          totalOccurrences == null || alreadyGenerated < totalOccurrences!,
        EndConditionType.onDate =>
          endDate == null ||
              date.isBefore(
                DateTime(endDate!.year, endDate!.month, endDate!.day + 1),
              ),
      };

  /// The occurrences still to come, up to and including [until].
  Iterable<DateTime> occurrencesUntil(DateTime until) sync* {
    if (status != RuleStatus.active) return;
    var date = nextOccurrenceDate;
    var generated = occurrencesGenerated;
    while (!date.isAfter(until) && runsOn(date, generated)) {
      yield date;
      date = occurrenceAfter(date);
      generated++;
    }
  }

  static DateTime _onDay(DateTime time, DateTime month, int day) => DateTime(
    month.year,
    month.month,
    min(day, DateTime(month.year, month.month + 1, 0).day),
    time.hour,
    time.minute,
    time.second,
    time.millisecond,
    time.microsecond,
  );
}
