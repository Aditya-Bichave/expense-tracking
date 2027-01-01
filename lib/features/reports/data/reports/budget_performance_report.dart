import 'dart:math';

import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget_enums.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget_status.dart';
import 'package:expense_tracker/features/budgets/domain/repositories/budget_repository.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';
import 'package:flutter/material.dart' show Colors;

class BudgetPerformanceReport {
  const BudgetPerformanceReport(this._budgets, this._expenses);

  final BudgetRepository _budgets;
  final ExpenseRepository _expenses;

  Result<BudgetPerformanceReportData> build({
    required Period period,
    required bool compare,
    List<String>? budgetIds,
    List<String>? accountIds,
  }) => withPreviousPeriod(
    period: period,
    compare: compare,
    calculate: (period) => _calculate(period, budgetIds, accountIds),
    merge: (current, previous, _) {
      final earlier = <String, BudgetPerformanceData>{
        for (final data in previous?.performanceData ?? const [])
          data.budget.id: data,
      };
      return BudgetPerformanceReportData(
        performanceData: [
          for (final data in current.performanceData)
            _merge(data, earlier[data.budget.id]),
        ],
        previousPerformanceData: compare ? earlier.values.toList() : null,
      );
    },
  );

  static BudgetPerformanceData _merge(
    BudgetPerformanceData current,
    BudgetPerformanceData? previous,
  ) => BudgetPerformanceData(
    budget: current.budget,
    actualSpending: ComparisonValue(
      currentValue: current.currentActualSpending,
      previousValue: previous?.currentActualSpending,
    ),
    varianceAmount: ComparisonValue(
      currentValue: current.currentVarianceAmount,
      previousValue: previous?.currentVarianceAmount,
    ),
    currentVariancePercent: current.currentVariancePercent,
    previousVariancePercent: previous?.currentVariancePercent,
    health: current.health,
    statusColor: current.statusColor,
  );

  Result<BudgetPerformanceReportData> _calculate(
    Period period,
    List<String>? budgetIds,
    List<String>? accountIds,
  ) async {
    final (budgetResult, expenseResult) = await (
      _budgets.getBudgets(),
      _expenses.getExpenses(
        startDate: period.start,
        endDate: period.end,
        accountId: accountIds?.join(','),
      ),
    ).wait;

    return budgetResult.flatMap((all) {
      final wanted = budgetIds?.toSet() ?? const <String>{};
      final budgets = [
        for (final budget in all)
          if (wanted.isEmpty || wanted.contains(budget.id)) budget,
      ];
      if (budgets.isEmpty) {
        return const Right(BudgetPerformanceReportData(performanceData: []));
      }
      return expenseResult.map((expenses) {
        final byCategory = <String, List<ExpenseModel>>{};
        for (final expense in expenses) {
          if (expense.categoryId case final id?) {
            (byCategory[id] ??= []).add(expense);
          }
        }
        return BudgetPerformanceReportData(
          performanceData:
              [
                for (final budget in budgets)
                  _performance(budget, period, switch (budget) {
                    Budget(
                      type: BudgetType.categorySpecific,
                      :final categoryIds?,
                    ) =>
                      categoryIds.expand((id) => byCategory[id] ?? const []),
                    _ => expenses,
                  }),
              ]..sort(
                (a, b) => a.budget.name.toLowerCase().compareTo(
                  b.budget.name.toLowerCase(),
                ),
              ),
        );
      });
    });
  }

  static BudgetPerformanceData _performance(
    Budget budget,
    Period period,
    Iterable<ExpenseModel> expenses,
  ) {
    // A one-time budget has dates of its own; others cover the whole report.
    final (start, end) = switch (budget) {
      Budget(
        period: BudgetPeriodType.oneTime,
        :final startDate?,
        :final endDate?,
      ) =>
        (startDate, endDate),
      _ => (period.start, period.end),
    };
    final firstDay = Bucket.day.startOf(start);
    final afterEnd = Bucket.day.startOf(end).addDays(1);

    var spent = 0.0;
    for (final expense in expenses) {
      if (!expense.date.isBefore(firstDay) && expense.date.isBefore(afterEnd)) {
        spent += expense.amount;
      }
    }

    // A monthly budget is compared over as many months as the report covers.
    final days = Bucket.day.unitsBefore(period.end, period.start) + 1;
    final months = budget.period == BudgetPeriodType.recurringMonthly
        ? max(1, (days / 30.44).round())
        : 1;
    budget = budget.copyWith(targetAmount: budget.targetAmount * months);
    final target = budget.targetAmount;
    final variance = target - spent;
    final status = BudgetWithStatus.calculate(
      budget: budget,
      amountSpent: spent,
      thrivingColor: Colors.green,
      nearingLimitColor: Colors.orange,
      overLimitColor: Colors.red,
    );
    return BudgetPerformanceData(
      budget: budget,
      actualSpending: ComparisonValue(currentValue: spent),
      varianceAmount: ComparisonValue(currentValue: variance),
      currentVariancePercent: target > 0
          ? variance / target * 100
          : (spent > 0 ? double.negativeInfinity : 0),
      health: status.health,
      statusColor: status.statusColor,
    );
  }
}
