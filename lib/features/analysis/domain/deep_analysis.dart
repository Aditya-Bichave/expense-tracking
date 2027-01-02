import 'dart:math';

import 'package:collection/collection.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/analysis/domain/basic_analysis.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

typedef Forecast = ({
  /// Totals from today to the last day of the month.
  List<double> low,
  List<double> middle,
  List<double> high,
  int months,
});
typedef Trend = ({String name, List<double> months, double perMonth});
typedef Unusual = ({TransactionEntity purchase, double usual});
typedef PriceRise = ({String name, double before, double now});
typedef SizeBucket = ({double from, double? to, int count, double total});
typedef Comparison = ({double usual, double now, List<Share> changes});

/// Why it happened and what comes next. Part of Pro.
///
/// Everything that needs more history than there is, is null or empty.
class DeepAnalysis {
  DeepAnalysis(this._data);

  final AnalysisData _data;

  /// 1. The path of the income through an average month.
  /// The last three full months, or this one if there is none yet.
  late final ({double income, List<Share> spending}) cashFlow = () {
    final full = _data.lastFullMonths(3);
    final months = full.isEmpty ? [_data.thisMonth] : full;
    final spending = AnalysisData.topCategories(
      months.expand(_data.expensesIn),
      5,
    );
    return (
      income: AnalysisData.sum(months.expand(_data.incomesIn)) / months.length,
      spending: [
        for (final s in spending)
          (name: s.name, amount: s.amount / months.length, color: s.color),
      ],
    );
  }();

  /// 2. Spending of every day in the last 26 weeks, Mondays first. Days that
  /// are still to come are null.
  late final List<double?> calendar = () {
    final monday = _data.today.addDays(
      1 - _data.today.weekday - 25 * DateTime.daysPerWeek,
    );
    return [
      for (var i = 0; i < 26 * DateTime.daysPerWeek; i++)
        monday.addDays(i).isAfter(_data.today)
            ? null
            : _data.spentByDay[monday.addDays(i)] ?? 0,
    ];
  }();
  DateTime calendarDay(int index) =>
      _data.today.addDays(1 - _data.today.weekday - 25 * 7 + index);

  /// 3. Where this month may end, if the rest of it goes like the same days of
  /// earlier months did: the cheapest, the middle and the dearest of them.
  late final Forecast? forecast = () {
    final months = _data.lastFullMonths(6);
    if (months.length < 2) return null;
    final today = _data.today.day;
    final lastDay = AnalysisData.daysIn(_data.thisMonth);
    final spent = _data.flowOf(_data.thisMonth).spent;

    double rest(DateTime month, int day) => AnalysisData.sum(
      _data
          .expensesIn(month)
          .where(
            (t) => t.date.day > today && (day == lastDay || t.date.day <= day),
          ),
    );
    final low = <double>[], middle = <double>[], high = <double>[];
    for (var day = today; day <= lastDay; day++) {
      final options = [
        for (final month in months) day == today ? 0.0 : rest(month, day),
      ];
      low.add(spent + options.min);
      middle.add(spent + AnalysisData.median(options));
      high.add(spent + options.max);
    }
    return (low: low, middle: middle, high: high, months: months.length);
  }();

  /// What was spent up to each day of this month, until today.
  late final List<double> runningTotal = BasicAnalysis(
    _data,
    _data.thisMonth,
  ).runningTotal;

  List<DateTime> get trendMonths => _data.fullMonths;
  bool get hasTrendHistory => trendMonths.length >= 3;

  /// 4. Categories that keep growing or shrinking. The slope is the median of
  /// those between all pairs of months, so that one odd month changes little.
  late final List<Trend> trends = () {
    final months = _data.fullMonths;
    if (months.length < 3) return const <Trend>[];
    final totals = {
      for (final month in months)
        month: AnalysisData.sumBy(
          _data.expensesIn(month),
          AnalysisData.categoryOf,
        ),
    };
    final found = <Trend>[];
    for (final name in totals.values.expand((m) => m.keys).toSet()) {
      final values = [for (final month in months) totals[month]![name] ?? 0.0];
      final slope = AnalysisData.median([
        for (var i = 0; i < values.length; i++)
          for (var j = i + 1; j < values.length; j++)
            (values[j] - values[i]) / (j - i),
      ]);
      // A change of 2% of the usual amount each month is a trend.
      if (slope.abs() >= values.average * 0.02 && slope != 0) {
        found.add((name: name, months: values, perMonth: slope));
      }
    }
    return found.sortedBy<num>((t) => -t.perMonth.abs()).take(5).toList();
  }();

  /// 5. Purchases of the last 90 days far above what their category usually
  /// costs, measured against the typical distance from the median.
  late final List<Unusual> unusual = () {
    final since = _data.today.addDays(-90);
    final found = <Unusual>[];
    final byCategory = _data.expenses
        .where((t) => !t.isRecurring)
        .groupListsBy(AnalysisData.categoryOf);
    for (final items in byCategory.values) {
      if (items.length < 8) continue;
      final usual = AnalysisData.median(items.map((t) => t.amount));
      final spread = max(
        AnalysisData.median(items.map((t) => (t.amount - usual).abs())),
        usual * 0.1,
      );
      for (final t in items) {
        if (t.date.isBefore(since) || t.amount < usual * 2) continue;
        if (0.6745 * (t.amount - usual) / spread > 3.5) {
          found.add((purchase: t, usual: usual));
        }
      }
    }
    return found
        .sortedBy<num>((u) => u.usual - u.purchase.amount)
        .take(5)
        .toList();
  }();

  /// 6. What makes this month different from the usual one by this day.
  late final Comparison? comparison = () {
    final months = _data.lastFullMonths(3);
    if (months.isEmpty) return null;
    final today = _data.today.day;
    final usual = AnalysisData.sumBy(
      months.expand(_data.expensesIn).where((t) => t.date.day <= today),
      AnalysisData.categoryOf,
    ).map((name, total) => MapEntry(name, total / months.length));
    final current = AnalysisData.sumBy(
      _data.expensesIn(_data.thisMonth),
      AnalysisData.categoryOf,
    );
    final changes =
        [
              for (final name in {...usual.keys, ...current.keys})
                (
                  name: name,
                  amount: (current[name] ?? 0) - (usual[name] ?? 0),
                  color: null,
                ),
            ]
            .where((c) => c.amount.abs() >= 0.005)
            .sortedBy<num>((c) => -c.amount.abs());
    final rest = changes.skip(4).map((c) => c.amount).sum;
    return (
      usual: usual.values.sum,
      now: current.values.sum,
      changes: [
        ...changes.take(4),
        if (rest.abs() >= 0.005) (name: 'Other', amount: rest, color: null),
      ],
    );
  }();

  /// Places that charge once a month, at about the same time.
  late final Map<String, List<TransactionEntity>> _monthly = () {
    final byPlace = _data.expenses.groupListsBy(AnalysisData.placeOf);
    return Map.fromEntries(
      byPlace.entries.where((entry) {
        final charges = entry.value;
        if (charges.length < 3) return false;
        for (var i = 1; i < charges.length; i++) {
          final gap = AnalysisData.daysBetween(
            charges[i - 1].date,
            charges[i].date,
          );
          if (gap < 24 || gap > 37) return false;
        }
        return true;
      }),
    );
  }();

  bool _isFixed(TransactionEntity t) =>
      t.isRecurring || _monthly.containsKey(AnalysisData.placeOf(t));

  /// 7. Bills that come anyway, and what was decided day by day.
  late final List<({DateTime month, double fixed, double flexible})>
  commitments = [
    for (final month in _data.lastFullMonths(6))
      (
        month: month,
        fixed: AnalysisData.sum(_data.expensesIn(month).where(_isFixed)),
        flexible: AnalysisData.sum(_data.expensesIn(month).whereNot(_isFixed)),
      ),
  ];

  /// 8. Regular charges that cost more than they used to. Bills that differ
  /// every time, like electricity, are left out.
  late final List<PriceRise> priceRises = () {
    final found = <PriceRise>[];
    for (final charges in _monthly.values) {
      final prices = {for (final t in charges) (t.amount * 100).round()};
      final before = charges.first.amount, now = charges.last.amount;
      if (prices.length > max(2, charges.length ~/ 3)) continue;
      if (now < before * 1.01) continue;
      // One that stopped coming does not cost anything any more.
      if (AnalysisData.daysBetween(charges.last.date, _data.today) > 45) {
        continue;
      }
      found.add((name: charges.last.title, before: before, now: now));
    }
    return found.sortedBy<num>((r) => r.before - r.now).take(5).toList();
  }();

  /// 9. How much of the last 90 days the places take together, largest first.
  late final List<double> concentration = () {
    final since = _data.today.addDays(-90);
    final totals = AnalysisData.sumBy(
      _data.expenses.where((t) => t.date.isAfter(since)),
      AnalysisData.placeOf,
    ).values.sorted((a, b) => b.compareTo(a));
    final all = totals.sum;
    if (all == 0) return const <double>[];
    var running = 0.0;
    return [for (final total in totals) (running += total) / all];
  }();

  /// How many places make up 80% of it.
  int get placesForMost => concentration.indexWhere((s) => s >= 0.7999) + 1;

  /// 10. The balance at the end of each week, oldest first. Counted back from
  /// what is on the accounts now.
  late final List<double> balances = () {
    if (_data.isEmpty) return const <double>[];
    double effect(TransactionEntity t) =>
        AnalysisData.isExpense(t) ? t.amount : -t.amount;
    var balance = _data.balance + _data.future.map(effect).sum;
    final result = [balance];
    final first = AnalysisData.dayOf(_data.past.first.date);
    var index = _data.past.length - 1;
    for (var back = 7; back <= 364; back += 7) {
      final day = _data.today.addDays(-back);
      if (day.isBefore(first)) break;
      while (index >= 0 && !_data.past[index].date.isBefore(day.addDays(1))) {
        balance += effect(_data.past[index--]);
      }
      result.add(balance);
    }
    return result.reversed.toList();
  }();

  /// How many months the balance lasts without any income.
  double? get runway {
    final months = _data.lastFullMonths(3);
    if (months.isEmpty || balances.isEmpty) return null;
    final spent = months.map((m) => _data.flowOf(m).spent).sum / months.length;
    return spent > 0 ? max(0, balances.last) / spent : null;
  }

  /// 11. Purchases of the last 90 days by size, on a 1-2-5 scale.
  late final List<SizeBucket> sizes = () {
    final since = _data.today.addDays(-90);
    final amounts = _data.expenses
        .where((t) => t.date.isAfter(since) && t.amount > 0)
        .map((t) => t.amount)
        .toList();
    if (amounts.length < 10) return const <SizeBucket>[];
    final middle = AnalysisData.median(amounts);
    final scale = [
      for (var power = -2; power <= 9; power++)
        for (final step in const [1, 2, 5]) step * pow(10, power).toDouble(),
    ];
    final center = scale.lastIndexWhere((edge) => edge <= middle);
    final start = max(0, center - 1);
    final edges = scale.sublist(start, min(scale.length, start + 5));
    return [
      for (var i = 0; i <= edges.length; i++)
        () {
          final from = i == 0 ? 0.0 : edges[i - 1];
          final to = i == edges.length ? null : edges[i];
          final inside = amounts.where(
            (a) => a >= from && (to == null || a < to),
          );
          return (from: from, to: to, count: inside.length, total: inside.sum);
        }(),
    ];
  }();

  /// 12. Spending per day in the four weeks after money came in.
  late final List<double>? afterPayday = () {
    if (_data.incomes.isEmpty) return null;
    final largest = _data.incomes.map((t) => t.amount).max;
    final paydays = {
      for (final t in _data.incomes)
        if (t.amount >= largest * 0.5) AnalysisData.dayOf(t.date),
    }.sorted((a, b) => a.compareTo(b));
    final totals = List.filled(4, 0.0);
    final days = List.filled(4, 0);
    for (final (index, payday) in paydays.indexed) {
      final next = index + 1 < paydays.length ? paydays[index + 1] : null;
      for (var i = 0; i < 28; i++) {
        final day = payday.addDays(i);
        if (day.isAfter(_data.today) || (next != null && !day.isBefore(next))) {
          break;
        }
        totals[i ~/ 7] += _data.spentByDay[day] ?? 0;
        days[i ~/ 7]++;
      }
    }
    // Two whole rounds at least, or it says more about one month than a habit.
    if (days.any((d) => d < 14)) return null;
    return [for (var i = 0; i < 4; i++) totals[i] / days[i]];
  }();
}
