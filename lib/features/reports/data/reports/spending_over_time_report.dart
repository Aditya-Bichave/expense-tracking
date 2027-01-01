import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';

typedef _Entry = ({DateTime date, double amount});

class SpendingOverTimeReport {
  const SpendingOverTimeReport(this._expenses, this._incomes);

  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;

  Result<SpendingTimeReportData> build({
    required Period period,
    required TimeSeriesGranularity granularity,
    required bool compare,
    List<String>? accountIds,
    List<String>? categoryIds,
    TransactionType type = TransactionType.expense,
  }) {
    final bucket = switch (granularity) {
      TimeSeriesGranularity.daily => Bucket.day,
      TimeSeriesGranularity.weekly => Bucket.week,
      TimeSeriesGranularity.monthly => Bucket.month,
    };
    return withPreviousPeriod(
      period: period,
      compare: compare,
      calculate: (period) async {
        final entries = await _fetch(period, type, accountIds, categoryIds);
        return entries.map(
          (entries) => SpendingTimeReportData(
            spendingData: _group(entries, bucket),
            granularity: granularity,
          ),
        );
      },
      merge: (current, previous, before) {
        final amounts = {
          for (final point in previous?.spendingData ?? const [])
            bucket.unitsBefore(before.end, point.date): point.currentAmount,
        };
        return SpendingTimeReportData(
          granularity: granularity,
          spendingData: [
            for (final point in current.spendingData)
              TimeSeriesDataPoint(
                date: point.date,
                amount: ComparisonValue(
                  currentValue: point.currentAmount,
                  previousValue:
                      amounts[bucket.unitsBefore(period.end, point.date)],
                ),
              ),
          ],
        );
      },
    );
  }

  Result<List<_Entry>> _fetch(
    Period period,
    TransactionType type,
    List<String>? accountIds,
    List<String>? categoryIds,
  ) async {
    final accounts = accountIds?.join(',');
    final categories = categoryIds?.join(',');
    if (type == TransactionType.income) {
      final result = await _incomes.getIncomes(
        startDate: period.start,
        endDate: period.end,
        accountId: accounts,
        categoryId: categories,
      );
      return result.map(
        (list) => [for (final i in list) (date: i.date, amount: i.amount)],
      );
    }
    final result = await _expenses.getExpenses(
      startDate: period.start,
      endDate: period.end,
      accountId: accounts,
      categoryId: categories,
    );
    return result.map(
      (list) => [for (final e in list) (date: e.date, amount: e.amount)],
    );
  }

  static List<TimeSeriesDataPoint> _group(List<_Entry> entries, Bucket bucket) {
    final amounts = <DateTime, double>{};
    for (final entry in entries) {
      final key = bucket.startOf(entry.date);
      amounts[key] = (amounts[key] ?? 0) + entry.amount;
    }
    return [
      for (final MapEntry(:key, :value) in amounts.entries)
        TimeSeriesDataPoint(
          date: key,
          amount: ComparisonValue(currentValue: value),
        ),
    ]..sort((a, b) => a.date.compareTo(b.date));
  }
}
