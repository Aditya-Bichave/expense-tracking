import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/budgets/data/models/budget_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:expense_tracker/features/group_expenses/data/models/group_expense_model.dart';
import 'package:expense_tracker/features/categories/data/models/user_history_rule_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_audit_log_model.dart';

import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:hive_ce/hive.dart';
import 'package:expense_tracker/core/utils/logger.dart';

class DataManagementRepositoryImpl implements DataManagementRepository {
  final Box<AssetAccountModel> _accountBox;
  final Box<ExpenseModel> _expenseBox;
  final Box<IncomeModel> _incomeBox;
  final Box<CategoryModel> _categoryBox;
  final Box<UserHistoryRuleModel> _userHistoryBox;
  final Box<BudgetModel> _budgetBox;
  final Box<GoalModel> _goalBox;
  final Box<GoalContributionModel> _contributionBox;
  final Box<RecurringRuleModel> _recurringRuleBox;
  final Box<RecurringRuleAuditLogModel> _recurringRuleAuditLogBox;
  final Box<SyncMutationModel> _outboxBox;
  final Box<GroupModel> _groupBox;
  final Box<GroupMemberModel> _groupMemberBox;
  final Box<GroupExpenseModel> _groupExpenseBox;

  DataManagementRepositoryImpl({
    required Box<AssetAccountModel> accountBox,
    required Box<ExpenseModel> expenseBox,
    required Box<IncomeModel> incomeBox,
    required Box<CategoryModel> categoryBox,
    required Box<UserHistoryRuleModel> userHistoryBox,
    required Box<BudgetModel> budgetBox,
    required Box<GoalModel> goalBox,
    required Box<GoalContributionModel> contributionBox,
    required Box<RecurringRuleModel> recurringRuleBox,
    required Box<RecurringRuleAuditLogModel> recurringRuleAuditLogBox,
    required Box<SyncMutationModel> outboxBox,
    required Box<GroupModel> groupBox,
    required Box<GroupMemberModel> groupMemberBox,
    required Box<GroupExpenseModel> groupExpenseBox,
  }) : _accountBox = accountBox,
       _expenseBox = expenseBox,
       _incomeBox = incomeBox,
       _categoryBox = categoryBox,
       _userHistoryBox = userHistoryBox,
       _budgetBox = budgetBox,
       _goalBox = goalBox,
       _contributionBox = contributionBox,
       _recurringRuleBox = recurringRuleBox,
       _recurringRuleAuditLogBox = recurringRuleAuditLogBox,
       _outboxBox = outboxBox,
       _groupBox = groupBox,
       _groupMemberBox = groupMemberBox,
       _groupExpenseBox = groupExpenseBox;

  @override
  Future<Either<Failure, AllData>> getAllDataForBackup() async {
    log.info("[DataMgmtRepo] getAllDataForBackup called.");
    try {
      final accounts = _accountBox.values.toList();
      final expenses = _expenseBox.values.toList();
      final incomes = _incomeBox.values.toList();
      final categories = _categoryBox.values.toList();
      log.info(
        "[DataMgmtRepo] Fetched: ${accounts.length} accounts, ${expenses.length} expenses, ${incomes.length} incomes, ${categories.length} categories.",
      );
      return Right(
        AllData(
          accounts: accounts,
          expenses: expenses,
          incomes: incomes,
          categories: categories,
          budgets: _budgetBox.values.toList(),
          goals: _goalBox.values.toList(),
          goalContributions: _contributionBox.values.toList(),
          recurringRules: _recurringRuleBox.values.toList(),
          userHistoryRules: _userHistoryBox.values.toList(),
        ),
      );
    } catch (e, s) {
      log.severe("[DataMgmtRepo] Error in getAllDataForBackup: $e\n$s");
      return Left(
        CacheFailure("Failed to retrieve data for backup: ${e.toString()}"),
      );
    }
  }

  @override
  Future<Either<Failure, void>> clearAllData() async {
    log.info("[DataMgmtRepo] clearAllData called.");
    try {
      log.info("[DataMgmtRepo] Clearing all Hive boxes...");
      // Clear boxes sequentially or concurrently
      final results = await Future.wait([
        _accountBox.clear(),
        _expenseBox.clear(),
        _incomeBox.clear(),
        _categoryBox.clear(),
        _userHistoryBox.clear(),
        _budgetBox.clear(),
        _goalBox.clear(),
        _contributionBox.clear(),
        _recurringRuleBox.clear(),
        _recurringRuleAuditLogBox.clear(),
        _outboxBox.clear(),
        _groupBox.clear(),
        _groupMemberBox.clear(),
        _groupExpenseBox.clear(),
      ]);
      log.info(
        "[DataMgmtRepo] All boxes cleared successfully. Cleared ${results.length} boxes.",
      );
      return const Right(null);
    } catch (e, s) {
      log.severe("[DataMgmtRepo] Error in clearAllData: $e\n$s");
      return Left(ClearDataFailure("Failed to clear data: ${e.toString()}"));
    }
  }

  @override
  Future<Either<Failure, void>> restoreData(AllData data) async {
    log.info("[DataMgmtRepo] restoreData called.");
    // Group data and the outbox are not in a backup. They are left alone: the
    // outbox may hold changes the server has not seen yet.
    final replacements = [
      _BoxReplacement(_accountBox, {for (final v in data.accounts) v.id: v}),
      _BoxReplacement(_expenseBox, {for (final v in data.expenses) v.id: v}),
      _BoxReplacement(_incomeBox, {for (final v in data.incomes) v.id: v}),
      _BoxReplacement(_categoryBox, {for (final v in data.categories) v.id: v}),
      if (data.budgets case final budgets?)
        _BoxReplacement(_budgetBox, {for (final v in budgets) v.id: v}),
      if (data.goals case final goals?)
        _BoxReplacement(_goalBox, {for (final v in goals) v.id: v}),
      if (data.goalContributions case final contributions?)
        _BoxReplacement(_contributionBox, {
          for (final v in contributions) v.id: v,
        }),
      if (data.recurringRules case final rules?)
        _BoxReplacement(_recurringRuleBox, {for (final v in rules) v.id: v}),
      if (data.userHistoryRules case final rules?)
        _BoxReplacement(_userHistoryBox, {for (final v in rules) v.ruleId: v}),
    ];

    final started = <_BoxReplacement<dynamic>>[];
    try {
      for (final replacement in replacements) {
        started.add(replacement);
        await replacement.apply();
      }
      log.info("[DataMgmtRepo] Restored ${replacements.length} boxes.");
      return const Right(null);
    } catch (e, s) {
      log.severe("[DataMgmtRepo] Restore failed, rolling back: $e\n$s");
      for (final replacement in started) {
        try {
          await replacement.undo();
        } catch (e, s) {
          log.severe("[DataMgmtRepo] Rollback failed: $e\n$s");
        }
      }
      return Left(RestoreFailure("Failed to restore data: $e"));
    }
  }
}

/// Swaps a box's contents and remembers the old ones so the swap can be undone.
class _BoxReplacement<T> {
  final Box<T> _box;
  final Map<String, T> _newContents;
  final Map<dynamic, T> _oldContents;

  _BoxReplacement(this._box, this._newContents)
    : _oldContents = Map<dynamic, T>.from(_box.toMap());

  Future<void> apply() => _replaceWith(_newContents);

  Future<void> undo() => _replaceWith(_oldContents);

  Future<void> _replaceWith(Map<dynamic, T> contents) async {
    await _box.clear();
    await _box.putAll(contents);
  }
}
