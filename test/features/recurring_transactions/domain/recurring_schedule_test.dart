import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_schedule.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:flutter_test/flutter_test.dart';

RecurringRule _rule({
  required Frequency frequency,
  required DateTime start,
  int interval = 1,
  EndConditionType end = EndConditionType.never,
  DateTime? endDate,
  int? occurrences,
  RuleStatus status = RuleStatus.active,
}) => RecurringRule(
  id: 'r',
  amount: 1,
  description: 'Rent',
  categoryId: 'c',
  accountId: 'a',
  transactionType: TransactionType.expense,
  frequency: frequency,
  interval: interval,
  startDate: start,
  endConditionType: end,
  endDate: endDate,
  totalOccurrences: occurrences,
  status: status,
  nextOccurrenceDate: start,
  occurrencesGenerated: 0,
);

void main() {
  test('a monthly rule on the 31st returns to it after short months', () {
    final dates = _rule(
      frequency: Frequency.monthly,
      start: DateTime(2026, 1, 31, 9),
    ).occurrencesUntil(DateTime(2026, 4, 30, 23));
    expect(dates, [
      DateTime(2026, 1, 31, 9),
      DateTime(2026, 2, 28, 9),
      DateTime(2026, 3, 31, 9),
      DateTime(2026, 4, 30, 9),
    ]);
  });

  test('a yearly rule on 29 February returns to it in leap years', () {
    final dates = _rule(
      frequency: Frequency.yearly,
      start: DateTime(2024, 2, 29),
    ).occurrencesUntil(DateTime(2028, 12, 31)).toList();
    expect(dates[1], DateTime(2025, 2, 28));
    expect(dates.last, DateTime(2028, 2, 29));
  });

  test('an interval below 1 still moves on', () {
    for (final interval in [0, -3]) {
      for (final frequency in Frequency.values) {
        final rule = _rule(
          frequency: frequency,
          start: DateTime(2026),
          interval: interval,
        );
        expect(
          rule.occurrenceAfter(DateTime(2026)).isAfter(DateTime(2026)),
          isTrue,
        );
      }
    }
  });

  test('the end date is the last day it runs, at any time of day', () {
    final dates = _rule(
      frequency: Frequency.daily,
      start: DateTime(2026, 6, 1, 18),
      end: EndConditionType.onDate,
      endDate: DateTime(2026, 6, 3),
    ).occurrencesUntil(DateTime(2026, 7));
    expect(dates.last, DateTime(2026, 6, 3, 18));
    expect(dates, hasLength(3));
  });

  test('stops after the given number, and when paused', () {
    RecurringRule weekly(RuleStatus status) => _rule(
      frequency: Frequency.weekly,
      start: DateTime(2026),
      end: EndConditionType.afterOccurrences,
      occurrences: 2,
      status: status,
    );
    final until = DateTime(2027);
    expect(weekly(RuleStatus.active).occurrencesUntil(until), hasLength(2));
    expect(weekly(RuleStatus.paused).occurrencesUntil(until), isEmpty);
  });
}
