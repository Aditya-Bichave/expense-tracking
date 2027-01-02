import 'dart:math';

import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_schedule.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

/// A charge that keeps coming back but has no recurring rule yet.
class DetectedSubscription extends Equatable {
  const DetectedSubscription({
    required this.title,
    required this.amount,
    required this.cadenceDays,
    required this.lastCharged,
    required this.charges,
  });

  final String title;
  final double amount;

  /// 7, 30 or 365.
  final int cadenceDays;
  final DateTime lastCharged;
  final int charges;

  double get yearlyCost => switch (cadenceDays) {
    7 => amount * 52,
    30 => amount * 12,
    _ => amount,
  };

  DateTime get nextExpected => lastCharged.addDays(cadenceDays);

  @override
  List<Object?> get props => [title, amount, cadenceDays, lastCharged, charges];
}

class CategorySpend extends Equatable {
  const CategorySpend({
    required this.id,
    required this.name,
    required this.thisMonth,
    required this.monthlyAverage,
    required this.usualByNow,
  });

  final String id;
  final String name;
  final double thisMonth;

  /// Per month, over the last three full months that have any data.
  final double monthlyAverage;

  /// What those months had reached by this day of the month.
  final double usualByNow;

  /// What a year of spending [percent] less here would leave over.
  double yearlySavingIfCutBy(double percent) =>
      monthlyAverage * 12 * percent / 100;

  @override
  List<Object?> get props => [id, name, thisMonth, monthlyAverage, usualByNow];
}

enum InsightKind {
  overPace,
  onTrack,
  categorySpike,
  subscriptions,
  duplicate,
  roundUp,
  noSpend,
}

class SavingsInsight extends Equatable {
  const SavingsInsight(this.kind, {this.subject, this.amount = 0});

  final InsightKind kind;

  /// The category or merchant this is about, if it is about one.
  final String? subject;
  final double amount;

  @override
  List<Object?> get props => [kind, subject, amount];
}

class SavingsSnapshot extends Equatable {
  const SavingsSnapshot({
    required this.expectedIncome,
    required this.spentThisMonth,
    required this.spentToday,
    required this.upcomingBills,
    required this.goalReserve,
    required this.daysLeft,
    required this.forecastSpend,
    required this.score,
    required this.noSpendStreak,
    required this.lastSevenDays,
    required this.roundUpThisMonth,
    required this.subscriptions,
    required this.categories,
    required this.insights,
    required this.recent,
  });

  /// Null when there is no income to plan with, so nothing can be called safe.
  final double? expectedIncome;
  final double spentThisMonth;
  final double spentToday;
  final double upcomingBills;
  final double goalReserve;

  /// Days left in the month, today included.
  final int daysLeft;
  final double forecastSpend;

  /// 0 to 100, or null without enough data.
  final int? score;
  final int noSpendStreak;

  /// Spending per day, oldest first, today last.
  final List<double> lastSevenDays;
  final double roundUpThisMonth;
  final List<DetectedSubscription> subscriptions;
  final List<CategorySpend> categories;
  final List<SavingsInsight> insights;
  final List<TransactionEntity> recent;

  /// What is left for the rest of the month after bills and goals.
  double? get safeThisMonth => expectedIncome == null
      ? null
      : expectedIncome! - spentThisMonth - upcomingBills - goalReserve;

  /// What can still be spent today without eating into later days. Negative
  /// once today has gone over its share.
  double? get safeToday {
    final month = safeThisMonth;
    if (month == null) return null;
    return (month + spentToday) / daysLeft - spentToday;
  }

  /// How full the month's money still is, from 0 to 1.
  double get remainingShare {
    final income = expectedIncome;
    if (income == null || income <= 0) return 0;
    return (safeThisMonth! / income).clamp(0.0, 1.0);
  }

  double get subscriptionsPerYear =>
      subscriptions.fold(0, (sum, s) => sum + s.yearlyCost);

  @override
  List<Object?> get props => [
    expectedIncome,
    spentThisMonth,
    spentToday,
    upcomingBills,
    goalReserve,
    daysLeft,
    forecastSpend,
    score,
    noSpendStreak,
    lastSevenDays,
    roundUpThisMonth,
    subscriptions,
    categories,
    insights,
    recent,
  ];
}

/// Works out what can be spent and where money could be saved.
///
/// Pure: everything, the time included, comes in as an argument. All of it
/// runs on the device, so no financial data leaves the phone for this.
class SavingsEngine {
  const SavingsEngine();

  /// How far back [build] needs [TransactionEntity]s.
  static const historyDays = 400;
  static const roundUpStep = 10;

  SavingsSnapshot build({
    required DateTime now,
    required List<TransactionEntity> transactions,
    required List<RecurringRule> rules,
    required List<Goal> goals,
    required double balance,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.addDays(1);
    final monthStart = DateTime(now.year, now.month);
    final monthEnd = DateTime(
      now.year,
      now.month + 1,
    ).subtract(const Duration(microseconds: 1));
    final daysLeft = monthEnd.day - now.day + 1;

    final past = transactions.where((t) => t.date.isBefore(tomorrow)).toList();
    final expenses = past
        .where((t) => t.type == TransactionType.expense)
        .toList();
    final incomes = past
        .where((t) => t.type == TransactionType.income)
        .toList();

    final monthExpenses = expenses.where((t) => !t.date.isBefore(monthStart));
    final spentThisMonth = _sum(monthExpenses);
    final spentToday = _sum(expenses.where((t) => !t.date.isBefore(today)));
    final earnedThisMonth = _sum(
      incomes.where((t) => !t.date.isBefore(monthStart)),
    );

    double upcoming(TransactionType type) => rules
        .where((rule) => rule.transactionType == type)
        .fold(
          0,
          (sum, rule) =>
              sum + rule.amount * rule.occurrencesUntil(monthEnd).length,
        );
    final upcomingBills = upcoming(TransactionType.expense);

    final months = _fullMonths(monthStart, past);
    double monthlyAverage(Iterable<TransactionEntity> items) => months.isEmpty
        ? 0
        : _sum(
                items.where(
                  (t) =>
                      !t.date.isBefore(months.last) &&
                      t.date.isBefore(monthStart),
                ),
              ) /
              months.length;
    final averageIncome = monthlyAverage(incomes);
    final averageSpend = monthlyAverage(expenses);

    // Early in the month the salary may not be in yet; the usual amount is a
    // better guide then than zero.
    final planned = earnedThisMonth + upcoming(TransactionType.income);
    final income = planned > 0 ? planned : averageIncome;
    final expectedIncome = income > 0 ? income : null;

    final dailyRate =
        _sum(
          expenses.where(
            (t) => !t.isRecurring && !t.date.isBefore(today.addDays(-29)),
          ),
        ) /
        _daysOfHistory(expenses, today, 30);
    final forecast =
        spentThisMonth + dailyRate * (daysLeft - 1) + upcomingBills;

    final spentByDay = <DateTime, double>{};
    for (final expense in expenses.where((t) => !t.isRecurring)) {
      final day = _day(expense.date);
      spentByDay[day] = (spentByDay[day] ?? 0) + expense.amount;
    }
    final streak = _noSpendStreak(spentByDay, today);
    final subscriptions = _subscriptions(expenses, today);
    final categories = _categories(expenses, months, monthStart, now);
    final roundUp = monthExpenses
        .where((t) => !t.isRecurring)
        .fold<double>(0, (sum, t) => sum + roundUpOf(t.amount));

    return SavingsSnapshot(
      expectedIncome: expectedIncome,
      spentThisMonth: spentThisMonth,
      spentToday: spentToday,
      upcomingBills: upcomingBills,
      goalReserve: _goalReserve(goals, now),
      daysLeft: daysLeft,
      forecastSpend: forecast,
      score: _score(
        income: expectedIncome,
        forecast: forecast,
        averageSpend: averageSpend,
        balance: balance,
        quietDays: [
          for (var ago = 0; ago < 30; ago++)
            if (!spentByDay.containsKey(today.addDays(-ago))) ago,
        ].length,
      ),
      noSpendStreak: streak,
      lastSevenDays: [
        for (var ago = 6; ago >= 0; ago--) spentByDay[today.addDays(-ago)] ?? 0,
      ],
      roundUpThisMonth: roundUp,
      subscriptions: subscriptions,
      categories: categories,
      insights: _insights(
        income: expectedIncome,
        forecast: forecast,
        categories: categories,
        averageSpend: averageSpend,
        subscriptions: subscriptions,
        duplicates: _duplicates(monthExpenses),
        roundUp: roundUp,
        streak: streak,
      ),
      recent: (past..sort((a, b) => b.date.compareTo(a.date))).take(5).toList(),
    );
  }

  /// What rounding [amount] up to the next [roundUpStep] would put aside.
  static double roundUpOf(double amount) {
    final cents = (amount * 100).round();
    const step = roundUpStep * 100;
    return ((step - cents % step) % step) / 100;
  }

  static double _sum(Iterable<TransactionEntity> items) =>
      items.fold(0, (sum, t) => sum + t.amount);

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Starts of up to three full months before this one, newest first, leaving
  /// out those from before the first transaction.
  static List<DateTime> _fullMonths(
    DateTime monthStart,
    List<TransactionEntity> past,
  ) {
    if (past.isEmpty) return const [];
    final first = past.map((t) => t.date).min;
    return [
      for (var ago = 1; ago <= 3; ago++)
        if (DateTime(
          monthStart.year,
          monthStart.month - ago + 1,
        ).isAfter(first))
          DateTime(monthStart.year, monthStart.month - ago),
    ];
  }

  static int _daysOfHistory(
    List<TransactionEntity> expenses,
    DateTime today,
    int atMost,
  ) {
    if (expenses.isEmpty) return atMost;
    final first = _day(expenses.map((t) => t.date).min);
    // Rounded, because a day is 23 or 25 hours long when the clocks change.
    final days = (today.difference(first).inHours / 24).round() + 1;
    return days.clamp(1, atMost);
  }

  /// Days in a row without spending. Today counts only while nothing has been
  /// spent, and days before the first expense never do.
  static int _noSpendStreak(Map<DateTime, double> spentByDay, DateTime today) {
    if (spentByDay.isEmpty || spentByDay.containsKey(today)) return 0;
    final first = spentByDay.keys.min;
    var streak = 0;
    for (
      var day = today;
      day.isAfter(first) && !spentByDay.containsKey(day);
      day = day.addDays(-1)
    ) {
      streak++;
    }
    return streak;
  }

  static double _goalReserve(List<Goal> goals, DateTime now) {
    var reserve = 0.0;
    for (final goal in goals) {
      final target = goal.targetDate;
      if (target == null || goal.isAchieved || goal.isArchived) continue;
      final months =
          (target.year - now.year) * 12 + target.month - now.month + 1;
      reserve += goal.amountRemaining / max(1, months);
    }
    return reserve;
  }

  static int? _score({
    required double? income,
    required double forecast,
    required double averageSpend,
    required double balance,
    required int quietDays,
  }) {
    if (income == null || forecast <= 0) return null;
    // A fifth of the income saved, three months of spending in reserve, and a
    // month no dearer than usual each earn full marks.
    final rate = ((income - forecast) / income / 0.20).clamp(0.0, 1.0);
    final monthly = averageSpend > 0 ? averageSpend : forecast;
    final buffer = (balance / monthly / 3).clamp(0.0, 1.0);
    final trend = averageSpend > 0
        ? (1.5 - forecast / averageSpend).clamp(0.0, 0.5) * 2
        : 0.5;
    final quiet = (quietDays / 10).clamp(0.0, 1.0);
    return (rate * 40 + buffer * 25 + trend * 20 + quiet * 15).round();
  }

  static final _noise = RegExp(r'[^a-z\p{L}]+', unicode: true);

  /// "NETFLIX #4431" and "Netflix 4502" are the same merchant.
  static String _merchant(TransactionEntity t) =>
      t.title.toLowerCase().replaceAll(_noise, ' ').trim();

  static List<DetectedSubscription> _subscriptions(
    List<TransactionEntity> expenses,
    DateTime today,
  ) {
    final found = <DetectedSubscription>[];
    final byMerchant = expenses
        .where((t) => !t.isRecurring && _merchant(t).isNotEmpty)
        .groupListsBy(_merchant);
    for (final charges in byMerchant.values) {
      if (charges.length < 2) continue;
      charges.sort((a, b) => a.date.compareTo(b.date));

      final amounts = charges
          .map((t) => t.amount)
          .sorted((a, b) => a.compareTo(b));
      final median = amounts[amounts.length ~/ 2];
      if (amounts.any((a) => (a - median).abs() > median * 0.1)) continue;

      final gaps = [
        for (var i = 1; i < charges.length; i++)
          (_day(charges[i].date).difference(_day(charges[i - 1].date)).inHours /
                  24)
              .round(),
      ];
      bool every(int low, int high) => gaps.every((g) => g >= low && g <= high);
      final sameAmount = amounts.first == amounts.last;
      final cadence = switch (charges.length) {
        >= 3 when every(26, 35) => 30,
        // Weekly habits look the same but for small differences in price.
        >= 4 when every(6, 8) && sameAmount => 7,
        >= 2 when every(355, 375) => 365,
        _ => null,
      };
      if (cadence == null) continue;

      final last = charges.last;
      // One that has missed its date by half a period was cancelled.
      if (today.isAfter(last.date.addDays(cadence + cadence ~/ 2))) continue;
      found.add(
        DetectedSubscription(
          title: last.title,
          amount: last.amount,
          cadenceDays: cadence,
          lastCharged: last.date,
          charges: charges.length,
        ),
      );
    }
    return found..sort((a, b) => b.yearlyCost.compareTo(a.yearlyCost));
  }

  static List<CategorySpend> _categories(
    List<TransactionEntity> expenses,
    List<DateTime> months,
    DateTime monthStart,
    DateTime now,
  ) {
    final result = <CategorySpend>[];
    final byCategory = expenses
        .where((t) => t.category != null)
        .groupListsBy((t) => t.category!.id);
    for (final MapEntry(key: id, value: items) in byCategory.entries) {
      final earlier = items.where(
        (t) =>
            months.isNotEmpty &&
            !t.date.isBefore(months.last) &&
            t.date.isBefore(monthStart),
      );
      final count = max(1, months.length);
      final spend = CategorySpend(
        id: id,
        name: items.first.category!.name,
        thisMonth: _sum(items.where((t) => !t.date.isBefore(monthStart))),
        monthlyAverage: _sum(earlier) / count,
        usualByNow: _sum(earlier.where((t) => t.date.day <= now.day)) / count,
      );
      if (spend.thisMonth > 0 || spend.monthlyAverage > 0) result.add(spend);
    }
    return result..sort(
      (a, b) => max(
        b.monthlyAverage,
        b.thisMonth,
      ).compareTo(max(a.monthlyAverage, a.thisMonth)),
    );
  }

  /// Same merchant, same amount, same day: often one purchase entered twice.
  static List<TransactionEntity> _duplicates(
    Iterable<TransactionEntity> expenses,
  ) {
    final seen = <(String, DateTime, int)>{};
    return [
      for (final t in expenses)
        if (!t.isRecurring &&
            !seen.add((_merchant(t), _day(t.date), (t.amount * 100).round())))
          t,
    ];
  }

  static List<SavingsInsight> _insights({
    required double? income,
    required double forecast,
    required List<CategorySpend> categories,
    required double averageSpend,
    required List<DetectedSubscription> subscriptions,
    required List<TransactionEntity> duplicates,
    required double roundUp,
    required int streak,
  }) {
    final spikes = [
      for (final c in categories)
        if (c.usualByNow > 0 &&
            c.thisMonth >= c.usualByNow * 1.4 &&
            c.thisMonth - c.usualByNow >= averageSpend * 0.05)
          SavingsInsight(
            InsightKind.categorySpike,
            subject: c.name,
            amount: c.thisMonth - c.usualByNow,
          ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    return [
      if (income != null && forecast > income)
        SavingsInsight(InsightKind.overPace, amount: forecast - income),
      for (final t in duplicates.take(2))
        SavingsInsight(
          InsightKind.duplicate,
          subject: t.title,
          amount: t.amount,
        ),
      ...spikes.take(2),
      if (subscriptions.isNotEmpty)
        SavingsInsight(
          InsightKind.subscriptions,
          subject: '${subscriptions.length}',
          amount: subscriptions.fold(0, (sum, s) => sum + s.yearlyCost),
        ),
      if (streak >= 2)
        SavingsInsight(InsightKind.noSpend, amount: streak.toDouble()),
      if (roundUp > 0) SavingsInsight(InsightKind.roundUp, amount: roundUp),
      if (income != null && forecast > 0 && forecast <= income)
        SavingsInsight(InsightKind.onTrack, amount: income - forecast),
    ];
  }
}
