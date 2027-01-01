import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/core/constants/app_constants.dart';
import 'package:expense_tracker/features/budgets/data/models/budget_model.dart';
import 'package:expense_tracker/features/categories/data/models/user_history_rule_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';

/// The user's own data, as written to and read from a backup file.
///
/// The nullable sections were added later. They are null when the backup
/// predates them, which tells a restore to leave that data alone rather than
/// erase it.
class AllData {
  final List<AssetAccountModel> accounts;
  final List<ExpenseModel> expenses;
  final List<IncomeModel> incomes;
  final List<CategoryModel> categories;
  final List<BudgetModel>? budgets;
  final List<GoalModel>? goals;
  final List<GoalContributionModel>? goalContributions;
  final List<RecurringRuleModel>? recurringRules;
  final List<UserHistoryRuleModel>? userHistoryRules;

  AllData({
    required this.accounts,
    required this.expenses,
    required this.incomes,
    required this.categories,
    this.budgets,
    this.goals,
    this.goalContributions,
    this.recurringRules,
    this.userHistoryRules,
  });

  static const _categories = 'categories';
  static const _budgets = 'budgets';
  static const _goals = 'goals';
  static const _goalContributions = 'goalContributions';
  static const _recurringRules = 'recurringRules';
  static const _userHistoryRules = 'userHistoryRules';

  Map<String, dynamic> toJson() => {
    AppConstants.backupAccountsKey: [for (final a in accounts) a.toJson()],
    AppConstants.backupExpensesKey: [for (final e in expenses) e.toJson()],
    AppConstants.backupIncomesKey: [for (final i in incomes) i.toJson()],
    _categories: [for (final c in categories) c.toJson()],
    _budgets: ?budgets?.map((b) => b.toJson()).toList(),
    _goals: ?goals?.map((g) => g.toJson()).toList(),
    _goalContributions: ?goalContributions?.map((c) => c.toJson()).toList(),
    _recurringRules: ?recurringRules?.map((r) => r.toJson()).toList(),
    _userHistoryRules: ?userHistoryRules?.map((r) => r.toJson()).toList(),
  };

  factory AllData.fromJson(Map<String, dynamic> json) {
    List<T>? section<T>(String key, T Function(Map<String, dynamic>) fromJson) {
      final items = json[key] as List<dynamic>?;
      return items == null
          ? null
          : [for (final item in items) fromJson(item as Map<String, dynamic>)];
    }

    return AllData(
      accounts:
          section(AppConstants.backupAccountsKey, AssetAccountModel.fromJson) ??
          [],
      expenses:
          section(AppConstants.backupExpensesKey, ExpenseModel.fromJson) ?? [],
      incomes:
          section(AppConstants.backupIncomesKey, IncomeModel.fromJson) ?? [],
      categories: section(_categories, CategoryModel.fromJson) ?? [],
      budgets: section(_budgets, BudgetModel.fromJson),
      goals: section(_goals, GoalModel.fromJson),
      goalContributions: section(
        _goalContributions,
        GoalContributionModel.fromJson,
      ),
      recurringRules: section(_recurringRules, RecurringRuleModel.fromJson),
      userHistoryRules: section(
        _userHistoryRules,
        UserHistoryRuleModel.fromJson,
      ),
    );
  }
}

abstract class DataManagementRepository {
  Future<Either<Failure, AllData>> getAllDataForBackup();
  Future<Either<Failure, void>> clearAllData();

  /// Replaces the stored data with [data]. If that fails part-way, what was
  /// there before is put back.
  Future<Either<Failure, void>> restoreData(AllData data);
}
