import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget_status.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal_contribution.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/charts/budget_performance_bar_chart.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/charts/goal_contribution_chart.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/charts/income_expense_bar_chart.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/charts/spending_bar_chart.dart';
import 'package:expense_tracker/features/reports/presentation/widgets/charts/time_series_line_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/pump_app.dart';

/// What the charts say when a bar or a point is touched.
void main() {
  Future<void> show(WidgetTester tester, Widget chart) =>
      pumpWidgetWithProviders(
        tester: tester,
        widget: Scaffold(
          body: Center(child: SizedBox(width: 380, height: 260, child: chart)),
        ),
      );

  String text(String title, List<TextSpan>? more) =>
      '$title${more?.map((s) => s.toPlainText()).join()}'.replaceAll('\n', '|');

  /// The label of every bar, from left to right.
  List<String> bars(WidgetTester tester) {
    final data = tester.widget<BarChart>(find.byType(BarChart)).data;
    return [
      for (final (i, group) in data.barGroups.indexed)
        for (final (j, rod) in group.barRods.indexed)
          switch (data.barTouchData.touchTooltipData.getTooltipItem(
            group,
            i,
            rod,
            j,
          )) {
            final item? => text(item.text, item.children),
            null => '',
          },
    ];
  }

  Future<void> tapAcross(WidgetTester tester, Finder chart) async {
    final box = tester.getRect(chart);
    for (var x = 0.15; x < 1; x += 0.05) {
      await tester.tapAt(
        Offset(box.left + box.width * x, box.bottom - box.height * 0.2),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  const both = ComparisonValue(currentValue: 50.0, previousValue: 40.0);

  group('spending over time', () {
    for (final (granularity, label) in [
      (TimeSeriesGranularity.daily, 'Mon, Mar 2, 2026'),
      (TimeSeriesGranularity.weekly, 'Week: Mar 2 - Mar 8'),
      (TimeSeriesGranularity.monthly, 'March 2026'),
    ]) {
      testWidgets('${granularity.name}, compared', (tester) async {
        final step = switch (granularity) {
          TimeSeriesGranularity.daily => 1,
          TimeSeriesGranularity.weekly => 7,
          TimeSeriesGranularity.monthly => 31,
        };
        final tapped = <int>{};
        await show(
          tester,
          TimeSeriesLineChart(
            granularity: granularity,
            showComparison: true,
            onTapSpot: tapped.add,
            data: [
              for (var i = 0; i < 12; i++)
                TimeSeriesDataPoint(
                  date: DateTime(2026, 3, 2 + i * step),
                  amount: both,
                ),
            ],
          ),
        );
        final chart = find.byType(LineChart);

        // Both lines are touched, and the chart wants an answer for each.
        final box = tester.getRect(chart);
        final finger = await tester.startGesture(box.center);
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await finger.up();
        await tester.pump();

        final data = tester.widget<LineChart>(chart).data;
        final labels = data.lineTouchData.touchTooltipData.getTooltipItems([
          for (final (i, line) in data.lineBarsData.indexed)
            LineBarSpot(line, i, line.spots.first),
        ]);
        expect(labels, hasLength(2));
        final shown = text(labels.first!.text, labels.first!.children);
        expect(shown, contains(label));
        expect(shown, allOf(contains('50'), contains('40')));
        expect(labels.last, isNull);

        await tapAcross(tester, chart);
        expect(tapped.length, greaterThan(3));
      });
    }
  });

  group('income and expense', () {
    final data = [
      IncomeExpensePeriodData(
        periodStart: DateTime(2026, 3),
        totalIncome: const ComparisonValue(
          currentValue: 90.0,
          previousValue: 80.0,
        ),
        totalExpense: both,
      ),
    ];

    testWidgets('names the month, also of a single one', (tester) async {
      final tapped = <(int, int)>{};
      await show(
        tester,
        IncomeExpenseBarChart(
          data: data,
          onTapBar: (group, rod) => tapped.add((group, rod)),
        ),
      );
      final labels = bars(tester);
      expect(labels, hasLength(2));
      expect(labels[0], allOf(contains('Mar 2026|Income'), contains('90')));
      expect(labels[1], allOf(contains('Mar 2026|Expense'), contains('50')));
      await tapAcross(tester, find.byType(BarChart));
      expect(tapped, isNotEmpty);
    });

    testWidgets('names both periods when compared', (tester) async {
      await show(
        tester,
        IncomeExpenseBarChart(
          data: data,
          showComparison: true,
          periodType: IncomeExpensePeriodType.yearly,
        ),
      );
      final labels = bars(tester);
      expect(labels, hasLength(4));
      expect(labels[0], allOf(contains('2026|Prev Income'), contains('80')));
      expect(labels[1], allOf(contains('2026|Income'), contains('90')));
      expect(labels[2], allOf(contains('2026|Prev Expense'), contains('40')));
      expect(labels[3], allOf(contains('2026|Expense'), contains('50')));
    });
  });

  group('budgets', () {
    BudgetPerformanceData item(Budget budget, double spent) =>
        BudgetPerformanceData(
          budget: budget,
          actualSpending: ComparisonValue(currentValue: spent),
          varianceAmount: ComparisonValue(
            currentValue: budget.targetAmount - spent,
          ),
          currentVariancePercent: 25,
          health: BudgetHealth.thriving,
          statusColor: Colors.green,
        );
    final budget = DemoData.sampleBudgets.first.toEntity();

    testWidgets('show target and spending', (tester) async {
      final tapped = <int>{};
      await show(
        tester,
        BudgetPerformanceBarChart(
          data: [item(budget, 123)],
          currencySymbol: r'$',
          onTapBar: tapped.add,
        ),
      );
      final labels = bars(tester);
      expect(labels, hasLength(2));
      expect(labels[0], contains('${budget.name}|Target'));
      expect(labels[1], allOf(contains('Actual'), contains('123')));
      expect(labels[1], contains('25%'));
      await tapAcross(tester, find.byType(BarChart));
      expect(tapped, {0});
    });

    testWidgets('show both periods when compared', (tester) async {
      await show(
        tester,
        BudgetPerformanceBarChart(
          data: [item(budget, 123)],
          previousData: [item(budget, 77)],
          currencySymbol: r'$',
        ),
      );
      final labels = bars(tester);
      expect(labels, hasLength(4));
      expect(labels[0], contains('Prev Target'));
      expect(labels[1], contains('|Target'));
      expect(labels[2], allOf(contains('Prev Actual'), contains('77')));
      expect(labels[3], allOf(contains('|Actual'), contains('123')));
    });
  });

  testWidgets('categories show what was spent before', (tester) async {
    CategorySpendingData item(double amount) => CategorySpendingData(
      categoryId: 'food',
      categoryName: 'Food',
      categoryColor: Colors.red,
      totalAmount: ComparisonValue(currentValue: amount),
      percentage: 1,
    );
    final tapped = <int>{};
    await show(
      tester,
      SpendingBarChart(
        data: [item(60)],
        previousData: [item(45)],
        onTapBar: tapped.add,
      ),
    );
    final labels = bars(tester);
    expect(labels, hasLength(2));
    expect(labels[0], allOf(contains('Food|Prev'), contains('45')));
    expect(labels[1], contains('60'));
    await tapAcross(tester, find.byType(BarChart));
    expect(tapped, {0});
  });

  testWidgets('a goal shows each contribution and the total', (tester) async {
    await show(
      tester,
      GoalContributionChart(
        contributions: [
          for (final (i, amount) in [10.0, 25.0].indexed)
            GoalContribution(
              id: '$i',
              goalId: 'g',
              amount: amount,
              date: DateTime(2026, 3, 1 + i),
              createdAt: DateTime(2026, 3, 1 + i),
            ),
        ],
      ),
    );
    final data = tester.widget<LineChart>(find.byType(LineChart)).data;
    final line = data.lineBarsData.single;
    final label = data.lineTouchData.touchTooltipData.getTooltipItems([
      LineBarSpot(line, 0, line.spots.last),
    ]).single!;
    expect(
      text(label.text, label.children),
      allOf(contains('25'), contains('35')),
    );
  });
}
