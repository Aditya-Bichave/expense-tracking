import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/budgets/domain/repositories/budget_repository.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_contribution_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/budget_performance_report.dart';
import 'package:expense_tracker/features/reports/data/reports/goal_progress_report.dart';
import 'package:expense_tracker/features/reports/data/reports/income_expense_report.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/data/reports/spending_by_category_report.dart';
import 'package:expense_tracker/features/reports/data/reports/spending_over_time_report.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';
import 'package:expense_tracker/features/reports/domain/repositories/report_repository.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

class ReportRepositoryImpl implements ReportRepository {
  ReportRepositoryImpl({
    required ExpenseRepository expenseRepository,
    required IncomeRepository incomeRepository,
    required CategoryRepository categoryRepository,
    required BudgetRepository budgetRepository,
    required GoalRepository goalRepository,
    required GoalContributionRepository goalContributionRepository,
  }) : _byCategory = SpendingByCategoryReport(
         expenseRepository,
         categoryRepository,
       ),
       _overTime = SpendingOverTimeReport(expenseRepository, incomeRepository),
       _incomeExpense = IncomeExpenseReport(
         expenseRepository,
         incomeRepository,
       ),
       _budgets = BudgetPerformanceReport(budgetRepository, expenseRepository),
       _goals = GoalProgressReport(goalRepository, goalContributionRepository);

  final SpendingByCategoryReport _byCategory;
  final SpendingOverTimeReport _overTime;
  final IncomeExpenseReport _incomeExpense;
  final BudgetPerformanceReport _budgets;
  final GoalProgressReport _goals;

  /// Turns anything thrown while building the [name] report into a failure.
  static Result<T> _guard<T>(String name, Result<T> Function() build) async {
    try {
      return await build();
    } catch (e, s) {
      log.severe('[ReportRepo] Failed to generate $name report: $e\n$s');
      return Left(UnexpectedFailure('Failed to generate $name report: $e'));
    }
  }

  @override
  Result<SpendingCategoryReportData> getSpendingByCategory({
    required DateTime startDate,
    required DateTime endDate,
    List<String>? accountIds,
    List<String>? categoryIds,
    TransactionType? transactionType,
    bool compareToPrevious = false,
  }) async {
    if (transactionType == TransactionType.income) {
      return const Right(
        SpendingCategoryReportData(
          totalSpending: ComparisonValue(currentValue: 0),
          spendingByCategory: [],
        ),
      );
    }
    return _guard(
      'category spending',
      () => _byCategory.build(
        period: (start: startDate, end: endDate),
        compare: compareToPrevious,
        accountIds: accountIds,
        categoryIds: categoryIds,
      ),
    );
  }

  @override
  Result<SpendingTimeReportData> getSpendingOverTime({
    required DateTime startDate,
    required DateTime endDate,
    required TimeSeriesGranularity granularity,
    List<String>? accountIds,
    List<String>? categoryIds,
    TransactionType? transactionType,
    bool compareToPrevious = false,
  }) => _guard(
    'spending over time',
    () => _overTime.build(
      period: (start: startDate, end: endDate),
      granularity: granularity,
      compare: compareToPrevious,
      accountIds: accountIds,
      categoryIds: categoryIds,
      type: transactionType ?? TransactionType.expense,
    ),
  );

  @override
  Result<IncomeExpenseReportData> getIncomeVsExpense({
    required DateTime startDate,
    required DateTime endDate,
    required IncomeExpensePeriodType periodType,
    List<String>? accountIds,
    bool compareToPrevious = false,
  }) => _guard(
    'income vs expense',
    () => _incomeExpense.build(
      period: (start: startDate, end: endDate),
      periodType: periodType,
      compare: compareToPrevious,
      accountIds: accountIds,
    ),
  );

  @override
  Result<BudgetPerformanceReportData> getBudgetPerformance({
    required DateTime startDate,
    required DateTime endDate,
    List<String>? budgetIds,
    List<String>? accountIds,
    bool compareToPrevious = false,
  }) => _guard(
    'budget performance',
    () => _budgets.build(
      period: (start: startDate, end: endDate),
      compare: compareToPrevious,
      budgetIds: budgetIds,
      accountIds: accountIds,
    ),
  );

  @override
  Result<GoalProgressReportData> getGoalProgress({
    List<String>? goalIds,
    bool calculateComparisonRate = false,
  }) => _guard('goal progress', () => _goals.build(goalIds: goalIds));

  @override
  Result<List<TimeSeriesDataPoint>> getRecentDailySpending({
    int days = 7,
    List<String>? accountIds,
    List<String>? categoryIds,
  }) => _guard('recent spending', () async {
    final now = DateTime.now();
    final today = Bucket.day.startOf(now);
    final report = await _overTime.build(
      period: (
        start: today.addDays(1 - days),
        end: DateTime(now.year, now.month, now.day, 23, 59, 59),
      ),
      granularity: TimeSeriesGranularity.daily,
      compare: false,
      accountIds: accountIds,
      categoryIds: categoryIds,
    );
    return report.map(
      (data) => lastDays(days, {
        for (final point in data.spendingData) point.date: point.currentAmount,
      }),
    );
  });

  @override
  Result<List<TimeSeriesDataPoint>> getRecentDailyContributions(
    String goalId, {
    int days = 30,
  }) => _guard(
    'recent contributions',
    () => _goals.recentDailyContributions(goalId, days),
  );
}
