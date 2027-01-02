import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/analysis/domain/basic_analysis.dart';
import 'package:expense_tracker/features/analysis/domain/deep_analysis.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/entities/category_type.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:flutter_test/flutter_test.dart';

Category category(String name) => Category(
  id: name,
  name: name,
  iconName: 'question',
  colorHex: '#FF8800',
  type: CategoryType.expense,
  isCustom: false,
);

TransactionEntity spend(
  DateTime date,
  double amount, {
  String title = 'Shop',
  String? of = 'Food',
  bool isRecurring = false,
}) => TransactionEntity(
  id: '$title$date$amount',
  type: TransactionType.expense,
  title: title,
  amount: amount,
  date: date,
  category: of == null ? null : category(of),
  isRecurring: isRecurring,
);

TransactionEntity earn(DateTime date, double amount) => TransactionEntity(
  id: 'income$date',
  type: TransactionType.income,
  title: 'Salary',
  amount: amount,
  date: date,
);

void main() {
  final now = DateTime(2026, 6, 15, 18);
  AnalysisData data(List<TransactionEntity> items, {double balance = 0}) =>
      AnalysisData(now: now, transactions: items, balance: balance);
  BasicAnalysis basic(List<TransactionEntity> items, [int month = 6]) =>
      BasicAnalysis(data(items), DateTime(2026, month));
  DeepAnalysis deep(List<TransactionEntity> items, {double balance = 0}) =>
      DeepAnalysis(data(items, balance: balance));

  group('full months', () {
    test('leave out the one that records start in the middle of', () {
      expect(data([spend(DateTime(2026, 3, 20), 1)]).fullMonths, [
        DateTime(2026, 4),
        DateTime(2026, 5),
      ]);
      expect(
        data([spend(DateTime(2026, 4, 2), 1)]).fullMonths.first,
        DateTime(2026, 4),
      );
    });

    test('are twelve at most, and none without entries', () {
      expect(data([spend(DateTime(2023), 1)]).fullMonths, hasLength(12));
      expect(data([]).fullMonths, isEmpty);
    });
  });

  group('basic', () {
    test('an entry for tomorrow has not happened yet', () {
      final a = basic([
        spend(DateTime(2026, 6, 15, 23), 10),
        spend(DateTime(2026, 6, 16), 99),
      ]);
      expect(a.spent, 10);
      expect(a.daily, hasLength(30));
      expect(a.daily[14], 10);
      expect(a.runningTotal, hasLength(15));
    });

    test('groups small categories, but never just one', () {
      List<TransactionEntity> categories(int count) => [
        for (var i = 1; i <= count; i++)
          spend(DateTime(2026, 6, i), i.toDouble(), of: 'C$i'),
      ];
      expect(basic(categories(6)).categories.last.name, 'C1');
      final seven = basic(categories(7)).categories;
      expect(seven, hasLength(6));
      expect(seven.last, (name: 'Everything else', amount: 3.0, color: null));
      expect(
        basic([spend(now, 1, of: null)]).categories.single.name,
        'Uncategorized',
      );
    });

    test('compares with the same day of the month before', () {
      final a = basic([
        spend(DateTime(2026, 5, 10), 40),
        spend(DateTime(2026, 5, 20), 500),
        spend(DateTime(2026, 6, 2), 100),
      ]);
      expect(a.changeFromPrevious, 60);
      expect(basic([spend(now, 5)]).changeFromPrevious, isNull);
    });

    test('compares whole months once they are over', () {
      final a = basic([
        spend(DateTime(2026, 4, 30), 40),
        spend(DateTime(2026, 5, 31), 100),
      ], 5);
      expect(a.changeFromPrevious, 60);
      expect(a.days, 31);
    });

    test('averages weekdays over the days that were recorded', () {
      // 2026-06-15 is a Monday; two Mondays are in the records.
      final a = basic([
        spend(DateTime(2026, 6, 8), 30),
        spend(DateTime(2026, 6, 15), 10),
      ]);
      expect(a.weekdays[0], 20);
      expect(a.weekdays.skip(1), everyElement(0));
    });

    test('finds the biggest purchases and places', () {
      final a = basic([
        for (var i = 1; i <= 7; i++)
          spend(DateTime(2026, 6, i), 10, title: 'Cafe #$i'),
        spend(DateTime(2026, 6, 3), 50, title: 'Shoes'),
      ]);
      expect(a.biggest.first.title, 'Shoes');
      expect(a.biggest, hasLength(5));
      expect(a.places.first.amount, 70);
      expect(a.places.first.visits, 7);
    });

    test('knows what was kept', () {
      expect(basic([earn(now, 200), spend(now, 50)]).savingsRate, 0.75);
      expect(basic([earn(now, 100), spend(now, 150)]).savingsRate, -0.5);
      expect(basic([spend(now, 50)]).savingsRate, isNull);
      expect(basic([spend(now, 50)]).recentMonths, hasLength(6));
    });
  });

  group('deep', () {
    test('has nothing to say without entries, and does not fail', () {
      final a = deep([]);
      expect(a.cashFlow.spending, isEmpty);
      expect(a.forecast, isNull);
      expect(a.trends, isEmpty);
      expect(a.unusual, isEmpty);
      expect(a.comparison, isNull);
      expect(a.commitments, isEmpty);
      expect(a.priceRises, isEmpty);
      expect(a.concentration, isEmpty);
      expect(a.balances, isEmpty);
      expect(a.runway, isNull);
      expect(a.sizes, isEmpty);
      expect(a.afterPayday, isNull);
    });

    test('cash flow is an average month', () {
      final flow = deep([
        for (final m in [3, 4, 5]) ...[
          earn(DateTime(2026, m), 300),
          spend(DateTime(2026, m, 4), m * 10),
        ],
      ]).cashFlow;
      expect(flow.income, 300);
      expect(flow.spending.single.amount, 40);
    });

    test('the calendar ends this week and starts on a Monday', () {
      final a = deep([spend(DateTime(2026, 6, 14), 9)]);
      expect(a.calendarDay(0).weekday, DateTime.monday);
      expect(a.calendar[25 * 7], 0, reason: 'today');
      expect(a.calendar[25 * 7 - 1], 9);
      expect(a.calendar.sublist(25 * 7 + 1), everyElement(isNull));
    });

    test('forecasts from how earlier months went on', () {
      final f = deep([
        for (final (m, rest) in [(3, 10.0), (4, 20.0), (5, 60.0)]) ...[
          spend(DateTime(2026, m, 3), 5),
          spend(DateTime(2026, m, m == 4 ? 30 : 31), rest),
        ],
        spend(DateTime(2026, 6, 3), 100),
      ]).forecast!;
      expect(f.low, hasLength(16));
      expect(f.middle.first, 100);
      // The 31st counts for the last day of June.
      expect((f.low.last, f.middle.last, f.high.last), (110, 120, 160));
      expect(f.months, 3);
      expect(deep([spend(DateTime(2026, 5), 1)]).forecast, isNull);
    });

    test('a trend is not made by one odd month', () {
      final a = deep([
        for (var m = 1; m <= 5; m++) ...[
          spend(DateTime(2026, m, 2), 100.0 + m * 10, of: 'Growing'),
          spend(DateTime(2026, m, 2), m == 4 ? 900 : 50, of: 'Odd'),
        ],
      ]);
      expect(a.trends.single.name, 'Growing');
      expect(a.trends.single.perMonth, 10);
      expect(a.hasTrendHistory, isTrue);
      expect(a.trendMonths, hasLength(5));
    });

    test('unusual is far above the usual of the category', () {
      final a = deep([
        for (var i = 1; i <= 12; i++) spend(DateTime(2026, 5, i), 10.0 + i % 3),
        spend(DateTime(2026, 6), 95, title: 'Party'),
        spend(DateTime(2026, 6, 2), 15, title: 'Lunch'),
        spend(DateTime(2026, 6), 900, title: 'Rent', of: 'Home'),
      ]);
      expect(a.unusual.single.purchase.title, 'Party');
      expect(a.unusual.single.usual, closeTo(11, 1));
    });

    test('explains the difference to a usual month', () {
      final c = deep([
        for (final m in [4, 5]) ...[
          spend(DateTime(2026, m, 3), 50),
          spend(DateTime(2026, m, 3), 20, of: 'Travel'),
          spend(DateTime(2026, m, 28), 500),
        ],
        spend(DateTime(2026, 6, 3), 90),
      ]).comparison!;
      expect((c.usual, c.now), (70, 90));
      expect(c.changes.map((x) => (x.name, x.amount)), [
        ('Food', 40.0),
        ('Travel', -20.0),
      ]);
    });

    test('tells fixed bills from the rest, and sees them rise', () {
      final a = deep([
        for (var m = 1; m <= 6; m++) ...[
          spend(DateTime(2026, m, 5), m < 5 ? 10 : 12, title: 'Streamflix'),
          spend(DateTime(2026, m, 6), 40.0 + m * 3, title: 'Electricity'),
          spend(DateTime(2026, m, 7), 7, title: 'Rule', isRecurring: true),
          spend(DateTime(2026, m, 7), 20),
          spend(DateTime(2026, m, 9), 20),
        ],
      ]);
      expect(a.commitments.last.fixed, 12 + 55 + 7);
      expect(a.commitments.last.flexible, 40);
      expect(a.priceRises.single, (
        name: 'Streamflix',
        before: 10.0,
        now: 12.0,
      ));
    });

    test('a cancelled subscription has no price rise', () {
      final a = deep([
        for (var m = 1; m <= 4; m++)
          spend(DateTime(2026, m, 5), m < 4 ? 10 : 12, title: 'Streamflix'),
      ]);
      expect(a.priceRises, isEmpty);
    });

    test('counts the places that matter', () {
      final a = deep([
        spend(DateTime(2026, 6, 1), 80, title: 'Big'),
        for (final t in ['A', 'B', 'C', 'D'])
          spend(DateTime(2026, 6, 2), 5, title: t),
      ]);
      expect(a.placesForMost, 1);
      expect(a.concentration.last, closeTo(1, 1e-9));
    });

    test('counts the balance back from today', () {
      final a = deep([
        earn(DateTime(2026, 6), 100),
        spend(DateTime(2026, 6, 8, 12), 30), // the end of last week
        spend(DateTime(2026, 6, 10), 20),
        spend(DateTime(2026, 6, 20), 500), // still to come
      ], balance: -450);
      expect(a.balances, [100, 100 - 30, 50]);
      expect(a.runway, isNull);
    });

    test('runway is the balance in months of spending', () {
      final a = deep([
        for (final m in [3, 4, 5]) spend(DateTime(2026, m), 100),
      ], balance: 250);
      expect(a.runway, 2.5);
    });

    test('sorts purchases by size without losing one', () {
      final items = [
        for (var i = 1; i <= 20; i++) spend(DateTime(2026, 6, 1), i * 3.0),
      ];
      final sizes = deep(items).sizes;
      expect(sizes.fold(0, (sum, s) => sum + s.count), 20);
      expect(sizes.first.from, 0);
      expect(sizes.last.to, isNull);
    });

    test('compares the weeks after payday', () {
      final weeks = deep([
        for (final m in [3, 4, 5]) ...[
          earn(DateTime(2026, m), 1000),
          spend(DateTime(2026, m, 2), 70),
          spend(DateTime(2026, m, 10), 7),
        ],
      ]).afterPayday!;
      expect(weeks, [10, 1, 0, 0]);
    });
  });
}
