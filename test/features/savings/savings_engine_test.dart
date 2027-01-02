import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/entities/category_type.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:flutter_test/flutter_test.dart';

var _id = 0;

TransactionEntity _t(
  double amount,
  DateTime date, {
  String title = 'Shop',
  TransactionType type = TransactionType.expense,
  Category? category,
  bool isRecurring = false,
}) => TransactionEntity(
  id: '${_id++}',
  type: type,
  title: title,
  amount: amount,
  date: date,
  category: category,
  isRecurring: isRecurring,
);

RecurringRule _rule(double amount, DateTime next, {TransactionType? type}) =>
    RecurringRule(
      id: 'r${_id++}',
      amount: amount,
      description: 'Rule',
      categoryId: 'c',
      accountId: 'a',
      transactionType: type ?? TransactionType.expense,
      frequency: Frequency.monthly,
      interval: 1,
      startDate: next,
      endConditionType: EndConditionType.never,
      status: RuleStatus.active,
      nextOccurrenceDate: next,
      occurrencesGenerated: 0,
    );

void main() {
  final now = DateTime(2026, 6, 20, 15); // 11 days left, today included

  SavingsSnapshot build(
    List<TransactionEntity> transactions, {
    List<RecurringRule> rules = const [],
    double balance = 0,
  }) => const SavingsEngine().build(
    now: now,
    transactions: transactions,
    rules: rules,
    goals: const [],
    balance: balance,
  );

  Iterable<InsightKind> kinds(SavingsSnapshot s) =>
      s.insights.map((i) => i.kind);

  test('an empty history claims nothing', () {
    final s = build([]);
    expect(s.expectedIncome, isNull);
    expect(s.safeToday, isNull);
    expect(s.score, isNull);
    expect(s.noSpendStreak, 0);
    expect(s.insights, isEmpty);
    expect(s.lastSevenDays, List.filled(7, 0));
  });

  test('safe to spend leaves room for the bills still to come', () {
    final s = build(
      [
        _t(3000, DateTime(2026, 6), type: TransactionType.income),
        _t(900, DateTime(2026, 6, 10)),
      ],
      rules: [
        _rule(1000, DateTime(2026, 6, 28)),
        _rule(500, DateTime(2026, 7, 2)), // next month's problem
      ],
    );
    expect(s.upcomingBills, 1000);
    expect(s.safeThisMonth, 1100);
    expect(s.daysLeft, 11);
    expect(s.safeToday, closeTo(100, 0.01));
  });

  test('uses the usual income until this month’s has arrived', () {
    final s = build([
      for (final month in [3, 4, 5])
        _t(2000, DateTime(2026, month), type: TransactionType.income),
    ]);
    expect(s.expectedIncome, closeTo(2000, 0.01));
  });

  test('future transactions do not count as spent', () {
    final s = build([_t(50, DateTime(2026, 6, 25))]);
    expect(s.spentThisMonth, 0);
    expect(s.recent, isEmpty);
  });

  group('subscriptions', () {
    final monthly = [
      DateTime(2026, 4, 5),
      DateTime(2026, 5, 5),
      DateTime(2026, 6, 5),
    ];

    test('finds a monthly charge despite reference numbers', () {
      final s = build([
        for (final (i, date) in monthly.indexed)
          _t(15, date, title: 'NETFLIX #44$i'),
      ]);
      expect(s.subscriptions.single.cadenceDays, 30);
      expect(s.subscriptionsPerYear, closeTo(180, 3));
      expect(kinds(s), contains(InsightKind.subscriptions));
    });

    test('ignores irregular shopping, varying prices and cancelled ones', () {
      expect(
        build([
          _t(15, DateTime(2026, 5)),
          _t(15, DateTime(2026, 5, 9)),
          _t(15, DateTime(2026, 6, 5)),
        ]).subscriptions,
        isEmpty,
      );
      expect(
        build([
          for (final (i, date) in monthly.indexed) _t(15 + i * 10, date),
        ]).subscriptions,
        isEmpty,
      );
      expect(
        build([
          for (final date in monthly)
            _t(15, DateTime(date.year, date.month - 3, date.day)),
        ]).subscriptions,
        isEmpty,
      );
    });
  });

  test('flags the same charge booked twice on one day', () {
    final day = DateTime(2026, 6, 18);
    final s = build([_t(42, day, title: 'Cab'), _t(42, day, title: 'Cab')]);
    final insight = s.insights.firstWhere(
      (i) => i.kind == InsightKind.duplicate,
    );
    expect((insight.subject, insight.amount), ('Cab', 42));
  });

  test('warns when the month is heading over the income', () {
    final s = build([
      _t(500, DateTime(2026, 6), type: TransactionType.income),
      for (var day = 1; day <= 20; day++) _t(40, DateTime(2026, 6, day)),
    ]);
    expect(s.forecastSpend, closeTo(1200, 1));
    expect(kinds(s), contains(InsightKind.overPace));
    expect(kinds(s), isNot(contains(InsightKind.onTrack)));
  });

  test('spots a category that costs more than usual', () {
    const food = Category(
      id: 'food',
      name: 'Food',
      iconName: 'food',
      colorHex: '#FF0000',
      type: CategoryType.expense,
      isCustom: false,
    );
    final s = build([
      for (final month in [3, 4, 5])
        _t(100, DateTime(2026, month, 2), category: food),
      _t(400, DateTime(2026, 6, 2), category: food),
    ]);
    expect(
      s.insights.firstWhere((i) => i.kind == InsightKind.categorySpike).subject,
      'Food',
    );
  });

  test('counts quiet days since the last spending, not bills', () {
    final s = build([
      _t(10, DateTime(2026, 6, 17)),
      _t(99, DateTime(2026, 6, 19), isRecurring: true),
    ]);
    expect(s.noSpendStreak, 3);
    expect(s.lastSevenDays, [0, 0, 0, 10, 0, 0, 0]);
  });

  test('round-ups are exact to the cent', () {
    expect(SavingsEngine.roundUpOf(12.34), closeTo(7.66, 1e-9));
    expect(SavingsEngine.roundUpOf(20), 0);
    expect(SavingsEngine.roundUpOf(0.1 + 0.2), closeTo(9.70, 1e-9));
  });

  test('the score rises with what is saved and stays within 0 and 100', () {
    List<TransactionEntity> month(double spent) => [
      _t(3000, DateTime(2026, 6), type: TransactionType.income),
      _t(spent, DateTime(2026, 6, 3)),
    ];
    final careful = build(month(300), balance: 100000).score!;
    final careless = build(month(3000), balance: -500).score!;
    expect(careful, greaterThan(careless));
    expect(careful, inInclusiveRange(0, 100));
    expect(careless, inInclusiveRange(0, 100));
  });
}
