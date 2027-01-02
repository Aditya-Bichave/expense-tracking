import 'dart:math';

import 'package:collection/collection.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

typedef Place = ({String name, double amount, int visits});

/// What happened in one month. Part of the Free plan.
class BasicAnalysis {
  BasicAnalysis(this._data, this.month);

  final AnalysisData _data;
  final DateTime month;

  late final List<TransactionEntity> _expenses = _data.expensesIn(month);

  bool get isCurrent => month == _data.thisMonth;

  /// Days that have passed: for the current month, until today.
  int get days => isCurrent ? _data.today.day : AnalysisData.daysIn(month);

  late final MonthFlow flow = _data.flowOf(month);
  double get spent => flow.spent;
  double get income => flow.income;

  /// 1. Where it went.
  late final List<Share> categories = AnalysisData.topCategories(_expenses, 5);

  /// 2. Spending on each day of the month.
  late final List<double> daily = _daily(month);

  /// 3. This month's running total next to the one before.
  late final List<double> runningTotal = _running(daily.take(days).toList());
  late final List<double> previousRunningTotal = _running(
    _daily(AnalysisData.addMonths(month, -1)),
  );

  /// More (or less) than at this point a month ago. Null without that month.
  double? get changeFromPrevious {
    final before = previousRunningTotal;
    if (before.isEmpty || before.last == 0) return null;
    final compared = isCurrent ? min(days, before.length) : before.length;
    return spent - before[compared - 1];
  }

  /// 4. Income and spending of the six months up to this one.
  late final List<MonthFlow> recentMonths = [
    for (var back = 5; back >= 0; back--)
      _data.flowOf(AnalysisData.addMonths(month, -back)),
  ];

  /// 5. What an average Monday to Sunday costs, over the last twelve weeks.
  late final List<double> weekdays = () {
    final totals = List.filled(7, 0.0);
    final counts = List.filled(7, 0);
    if (_data.isEmpty) return totals;
    final last = DateTime(month.year, month.month, days);
    final first = AnalysisData.dayOf(_data.past.first.date);
    for (var back = 0; back < 84; back++) {
      final day = last.addDays(-back);
      if (day.isBefore(first)) break;
      totals[day.weekday - 1] += _data.spentByDay[day] ?? 0;
      counts[day.weekday - 1]++;
    }
    return [for (var i = 0; i < 7; i++) totals[i] / max(1, counts[i])];
  }();

  /// 6. The largest single purchases.
  late final List<TransactionEntity> biggest = _expenses
      .sortedBy<num>((t) => -t.amount)
      .take(5)
      .toList();

  /// 7. Where most of it was paid.
  late final List<Place> places = _expenses
      .groupListsBy(AnalysisData.placeOf)
      .values
      .map(
        (visits) => (
          name: visits.last.title,
          amount: AnalysisData.sum(visits),
          visits: visits.length,
        ),
      )
      .sortedBy<num>((place) => -place.amount)
      .take(5)
      .toList();

  /// 8. The part of the income that was kept. Negative if more was spent.
  double? get savingsRate => income > 0 ? (income - spent) / income : null;

  List<double> _daily(DateTime month) => [
    for (var day = 1; day <= AnalysisData.daysIn(month); day++)
      _data.spentByDay[DateTime(month.year, month.month, day)] ?? 0,
  ];

  static List<double> _running(List<double> values) {
    var total = 0.0;
    return [for (final value in values) total += value];
  }
}
