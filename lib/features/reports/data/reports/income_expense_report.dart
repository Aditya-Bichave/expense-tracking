import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';

class IncomeExpenseReport {
  const IncomeExpenseReport(this._expenses, this._incomes);

  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;

  Result<IncomeExpenseReportData> build({
    required Period period,
    required IncomeExpensePeriodType periodType,
    required bool compare,
    List<String>? accountIds,
  }) {
    final bucket = switch (periodType) {
      IncomeExpensePeriodType.monthly => Bucket.month,
      IncomeExpensePeriodType.yearly => Bucket.year,
    };
    return withPreviousPeriod(
      period: period,
      compare: compare,
      calculate: (period) => _calculate(period, periodType, bucket, accountIds),
      merge: (current, previous, before) {
        final earlier = <int, IncomeExpensePeriodData>{
          for (final data in previous?.periodData ?? const [])
            bucket.unitsBefore(before.end, data.periodStart): data,
        };
        return IncomeExpenseReportData(
          periodType: periodType,
          periodData: [
            for (final data in current.periodData)
              _merge(
                data,
                earlier[bucket.unitsBefore(period.end, data.periodStart)],
              ),
          ],
        );
      },
    );
  }

  static IncomeExpensePeriodData _merge(
    IncomeExpensePeriodData current,
    IncomeExpensePeriodData? previous,
  ) => IncomeExpensePeriodData(
    periodStart: current.periodStart,
    totalIncome: ComparisonValue(
      currentValue: current.currentTotalIncome,
      previousValue: previous?.currentTotalIncome,
    ),
    totalExpense: ComparisonValue(
      currentValue: current.currentTotalExpense,
      previousValue: previous?.currentTotalExpense,
    ),
  );

  Result<IncomeExpenseReportData> _calculate(
    Period period,
    IncomeExpensePeriodType periodType,
    Bucket bucket,
    List<String>? accountIds,
  ) async {
    final accounts = accountIds?.join(',');
    final (expenseResult, incomeResult) = await (
      _expenses.getExpenses(
        startDate: period.start,
        endDate: period.end,
        accountId: accounts,
      ),
      _incomes.getIncomes(
        startDate: period.start,
        endDate: period.end,
        accountId: accounts,
      ),
    ).wait;

    return expenseResult.flatMap(
      (expenses) => incomeResult.map(
        (incomes) => IncomeExpenseReportData(
          periodType: periodType,
          periodData: _group(expenses, incomes, bucket),
        ),
      ),
    );
  }

  static List<IncomeExpensePeriodData> _group(
    List<ExpenseModel> expenses,
    List<IncomeModel> incomes,
    Bucket bucket,
  ) {
    final spent = <DateTime, double>{};
    for (final expense in expenses) {
      final key = bucket.startOf(expense.date);
      spent[key] = (spent[key] ?? 0) + expense.amount;
    }
    final earned = <DateTime, double>{};
    for (final income in incomes) {
      final key = bucket.startOf(income.date);
      earned[key] = (earned[key] ?? 0) + income.amount;
    }
    return [
      for (final start in {...spent.keys, ...earned.keys}.toList()..sort())
        IncomeExpensePeriodData(
          periodStart: start,
          totalIncome: ComparisonValue(currentValue: earned[start] ?? 0),
          totalExpense: ComparisonValue(currentValue: spent[start] ?? 0),
        ),
    ];
  }
}
