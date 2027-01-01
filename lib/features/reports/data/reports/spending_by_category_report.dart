import 'package:dartz/dartz.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';

class SpendingByCategoryReport {
  const SpendingByCategoryReport(this._expenses, this._categories);

  final ExpenseRepository _expenses;
  final CategoryRepository _categories;

  Result<SpendingCategoryReportData> build({
    required Period period,
    required bool compare,
    List<String>? accountIds,
    List<String>? categoryIds,
  }) => withPreviousPeriod(
    period: period,
    compare: compare,
    calculate: (period) => _calculate(period, accountIds, categoryIds),
    merge: (current, previous, _) => _merge(current, previous),
  );

  static SpendingCategoryReportData _merge(
    SpendingCategoryReportData current,
    SpendingCategoryReportData? previous,
  ) {
    final before = {
      for (final item in previous?.spendingByCategory ?? const [])
        item.categoryId: item.currentTotalAmount,
    };
    return SpendingCategoryReportData(
      previousSpendingByCategory: previous?.spendingByCategory,
      totalSpending: ComparisonValue(
        currentValue: current.currentTotalSpending,
        previousValue: previous?.currentTotalSpending,
      ),
      spendingByCategory: [
        for (final item in current.spendingByCategory)
          CategorySpendingData(
            categoryId: item.categoryId,
            categoryName: item.categoryName,
            categoryColor: item.categoryColor,
            totalAmount: ComparisonValue(
              currentValue: item.currentTotalAmount,
              previousValue: before[item.categoryId],
            ),
            percentage: item.percentage,
          ),
      ],
    );
  }

  Result<SpendingCategoryReportData> _calculate(
    Period period,
    List<String>? accountIds,
    List<String>? categoryIds,
  ) async {
    final (expenseResult, categoryResult) = await (
      _expenses.getExpenses(
        startDate: period.start,
        endDate: period.end,
        accountId: accountIds?.join(','),
        categoryId: categoryIds?.join(','),
      ),
      _categories.getAllCategories(),
    ).wait;

    return expenseResult.flatMap((expenses) {
      if (expenses.isEmpty) return Right(_summarize(const [], const []));
      return categoryResult.map(
        (categories) => _summarize(expenses, categories),
      );
    });
  }

  static SpendingCategoryReportData _summarize(
    List<ExpenseModel> expenses,
    List<Category> categories,
  ) {
    final categoriesById = {for (final c in categories) c.id: c};
    final uncategorized = Category.uncategorized;
    final amounts = <String, double>{};
    var total = 0.0;
    for (final expense in expenses) {
      final id = expense.categoryId ?? uncategorized.id;
      amounts[id] = (amounts[id] ?? 0) + expense.amount;
      total += expense.amount;
    }

    return SpendingCategoryReportData(
      totalSpending: ComparisonValue(currentValue: total),
      spendingByCategory: [
        for (final MapEntry(key: id, value: amount) in amounts.entries)
          _item(
            categoriesById[id] ?? uncategorized.copyWith(id: id),
            amount,
            total > 0 ? amount / total : 0,
          ),
      ]..sort((a, b) => b.currentTotalAmount.compareTo(a.currentTotalAmount)),
    );
  }

  static CategorySpendingData _item(
    Category category,
    double amount,
    double percentage,
  ) => CategorySpendingData(
    categoryId: category.id,
    categoryName: category.name,
    categoryColor: category.displayColor,
    totalAmount: ComparisonValue(currentValue: amount),
    percentage: percentage,
  );
}
