import 'dart:math';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

/// An amount with the name and colour it is drawn with.
typedef Share = ({String name, double amount, Color? color});
typedef MonthFlow = ({DateTime month, double income, double spent});

/// The transactions that every analysis reads from.
class AnalysisData {
  AnalysisData({
    required DateTime now,
    required List<TransactionEntity> transactions,
    this.balance = 0,
  }) : today = dayOf(now),
       _all = transactions.sortedBy((t) => t.date);

  /// Full months that are looked back on.
  static const monthsBack = 12;

  final DateTime today;

  /// On all accounts together, entries dated in the future included.
  final double balance;
  final List<TransactionEntity> _all;

  late final List<TransactionEntity> past = _all
      .where((t) => t.date.isBefore(today.addDays(1)))
      .toList();
  late final List<TransactionEntity> future = _all.skip(past.length).toList();
  late final List<TransactionEntity> expenses = past.where(isExpense).toList();
  late final List<TransactionEntity> incomes = past
      .whereNot(isExpense)
      .toList();

  bool get isEmpty => past.isEmpty;
  DateTime get thisMonth => monthOf(today);

  /// How many months ago something was last entered, at most as far back as
  /// can be looked at. On the first of a month, that is usually one.
  int get monthsSinceLastEntry {
    if (isEmpty) return 0;
    final last = past.last.date;
    final months =
        (today.year - last.year) * DateTime.monthsPerYear +
        today.month -
        last.month;
    return min(months, monthsBack - 1);
  }

  /// Oldest first. The month the records start in counts only if they start in
  /// its first week, because a part of a month would lower every average.
  late final List<DateTime> fullMonths = () {
    if (isEmpty) return const <DateTime>[];
    final first = past.first.date;
    final start = first.day <= 7
        ? monthOf(first)
        : DateTime(first.year, first.month + 1);
    return [
      for (var back = monthsBack; back >= 1; back--)
        if (!addMonths(thisMonth, -back).isBefore(start))
          addMonths(thisMonth, -back),
    ];
  }();

  List<DateTime> lastFullMonths(int count) =>
      fullMonths.skip(max(0, fullMonths.length - count)).toList();

  late final Map<DateTime, List<TransactionEntity>> expensesByMonth = expenses
      .groupListsBy((t) => monthOf(t.date));
  late final Map<DateTime, List<TransactionEntity>> incomesByMonth = incomes
      .groupListsBy((t) => monthOf(t.date));
  late final Map<DateTime, double> spentByDay = sumBy(
    expenses,
    (t) => dayOf(t.date),
  );

  List<TransactionEntity> expensesIn(DateTime month) =>
      expensesByMonth[month] ?? const [];
  List<TransactionEntity> incomesIn(DateTime month) =>
      incomesByMonth[month] ?? const [];
  MonthFlow flowOf(DateTime month) => (
    month: month,
    income: sum(incomesIn(month)),
    spent: sum(expensesIn(month)),
  );

  static bool isExpense(TransactionEntity t) =>
      t.type == TransactionType.expense;
  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime monthOf(DateTime d) => DateTime(d.year, d.month);
  static DateTime addMonths(DateTime month, int count) =>
      DateTime(month.year, month.month + count);
  static int daysIn(DateTime month) =>
      DateTime(month.year, month.month + 1, 0).day;

  /// Whole days from [a] to [b], also when the clocks change in between.
  static int daysBetween(DateTime a, DateTime b) =>
      (dayOf(b).difference(dayOf(a)).inHours / 24).round();

  static double sum(Iterable<TransactionEntity> items) =>
      items.fold(0, (total, t) => total + t.amount);

  static Map<K, double> sumBy<K>(
    Iterable<TransactionEntity> items,
    K Function(TransactionEntity) key,
  ) {
    final result = <K, double>{};
    for (final t in items) {
      result.update(key(t), (v) => v + t.amount, ifAbsent: () => t.amount);
    }
    return result;
  }

  static String categoryOf(TransactionEntity t) =>
      t.category?.name ?? 'Uncategorized';

  static final _noise = RegExp(r'[^\p{L}]+', unicode: true);

  /// "NETFLIX #4431" and "Netflix 4502" are the same place.
  static String placeOf(TransactionEntity t) {
    final letters = t.title.toLowerCase().replaceAll(_noise, ' ').trim();
    return letters.isEmpty ? t.title.trim() : letters;
  }

  /// The largest [count] categories, and the rest as one.
  static List<Share> topCategories(
    Iterable<TransactionEntity> items,
    int count,
  ) {
    final colors = {
      for (final t in items) categoryOf(t): t.category?.cachedDisplayColor,
    };
    final totals = sumBy(
      items,
      categoryOf,
    ).entries.sortedBy<num>((e) => -e.value);
    // One category more is not worth an "Other" of its own.
    final shown = totals.length == count + 1 ? count + 1 : count;
    final rest = totals.skip(shown).fold<double>(0, (s, e) => s + e.value);
    return [
      for (final e in totals.take(shown))
        (name: e.key, amount: e.value, color: colors[e.key]),
      if (rest > 0) (name: 'Everything else', amount: rest, color: null),
    ];
  }

  static double median(Iterable<double> values) {
    final sorted = values.sorted((a, b) => a.compareTo(b));
    if (sorted.isEmpty) return 0;
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
