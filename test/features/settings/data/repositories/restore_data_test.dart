import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/budgets/data/models/budget_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/categories/data/models/user_history_rule_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/group_expenses/data/models/group_expense_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_audit_log_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';
import 'package:expense_tracker/features/settings/data/repositories/data_management_repository_impl.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:expense_tracker/hive_registrar.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// Uses real boxes: what matters is what is in them afterwards, and mocked
/// boxes once hid that a restore erased budgets and goals.
void main() {
  late Directory dir;
  late DataManagementRepositoryImpl repository;
  late Box<AssetAccountModel> accounts;
  late Box<ExpenseModel> expenses;
  late Box<BudgetModel> budgets;
  late Box<GoalModel> goals;
  late Box<GoalContributionModel> contributions;
  late Box<RecurringRuleModel> rules;
  late Box<UserHistoryRuleModel> history;
  late Box<SyncMutationModel> outbox;

  setUpAll(() {
    if (!Hive.isAdapterRegistered(5)) Hive.registerAdapters();
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('restore-data-test');
    Hive.init(dir.path);
    accounts = await Hive.openBox('accounts');
    expenses = await Hive.openBox('expenses');
    budgets = await Hive.openBox('budgets');
    goals = await Hive.openBox('goals');
    contributions = await Hive.openBox('contributions');
    rules = await Hive.openBox('rules');
    history = await Hive.openBox('history');
    outbox = await Hive.openBox('outbox');
    repository = DataManagementRepositoryImpl(
      accountBox: accounts,
      expenseBox: expenses,
      incomeBox: await Hive.openBox<IncomeModel>('incomes'),
      categoryBox: await Hive.openBox<CategoryModel>('categories'),
      userHistoryBox: history,
      budgetBox: budgets,
      goalBox: goals,
      contributionBox: contributions,
      recurringRuleBox: rules,
      recurringRuleAuditLogBox: await Hive.openBox<RecurringRuleAuditLogModel>(
        'audit',
      ),
      outboxBox: outbox,
      groupBox: await Hive.openBox<GroupModel>('groups'),
      groupMemberBox: await Hive.openBox<GroupMemberModel>('members'),
      groupExpenseBox: await Hive.openBox<GroupExpenseModel>('groupExpenses'),
    );

    await accounts.put(
      'a1',
      AssetAccountModel(
        id: 'a1',
        name: 'Bank',
        typeIndex: 0,
        initialBalance: 100,
      ),
    );
    await budgets.put(
      'b1',
      BudgetModel(
        id: 'b1',
        name: 'Food',
        budgetTypeIndex: 0,
        targetAmount: 50,
        periodTypeIndex: 0,
        categoryIds: const ['c1'],
        createdAt: DateTime(2026),
      ),
    );
    await goals.put(
      'g1',
      GoalModel(
        id: 'g1',
        name: 'Trip',
        targetAmount: 500,
        statusIndex: 0,
        totalSavedCache: 20,
        createdAt: DateTime(2026),
      ),
    );
    await contributions.put(
      'gc1',
      GoalContributionModel(
        id: 'gc1',
        goalId: 'g1',
        amount: 20,
        date: DateTime(2026),
        createdAt: DateTime(2026),
      ),
    );
    await rules.put(
      'r1',
      RecurringRuleModel(
        id: 'r1',
        amount: 9,
        description: 'Music',
        categoryId: 'c1',
        accountId: 'a1',
        transactionTypeIndex: 0,
        frequencyIndex: 2,
        interval: 1,
        startDate: DateTime(2026),
        endConditionTypeIndex: 0,
        statusIndex: 0,
        nextOccurrenceDate: DateTime(2026, 2),
        occurrencesGenerated: 1,
      ),
    );
    await history.put(
      'h1',
      UserHistoryRuleModel(
        ruleId: 'h1',
        ruleType: 'merchant',
        matcher: 'cafe',
        assignedCategoryId: 'c1',
        timestamp: DateTime(2026),
      ),
    );
    await outbox.add(
      SyncMutationModel(
        id: 'm1',
        table: 'expenses',
        operation: OpType.create,
        payload: const {'id': 'm1'},
        createdAt: DateTime(2026),
      ),
    );
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  /// Through JSON, as in a real backup file.
  Future<AllData> backup() async {
    final data = (await repository.getAllDataForBackup()).fold(
      (failure) => fail(failure.message),
      (data) => data,
    );
    return AllData.fromJson(
      jsonDecode(jsonEncode(data.toJson())) as Map<String, dynamic>,
    );
  }

  test('a backup brings back everything the user created', () async {
    final data = await backup();
    await repository.clearAllData();
    expect(budgets.isEmpty && goals.isEmpty && rules.isEmpty, isTrue);

    expect((await repository.restoreData(data)).isRight(), isTrue);

    expect(accounts.get('a1')!.name, 'Bank');
    expect(budgets.get('b1')!.categoryIds, ['c1']);
    expect(goals.get('g1')!.totalSavedCache, 20);
    expect(contributions.get('gc1')!.goalId, 'g1');
    expect(rules.get('r1')!.nextOccurrenceDate, DateTime(2026, 2));
    expect(history.get('h1')!.matcher, 'cafe');
  });

  test('restoring replaces existing rows instead of merging', () async {
    final data = await backup();
    await accounts.put(
      'a2',
      AssetAccountModel(
        id: 'a2',
        name: 'Later',
        typeIndex: 0,
        initialBalance: 1,
      ),
    );

    await repository.restoreData(data);

    expect(accounts.keys, ['a1']);
  });

  test(
    'a backup from before budgets were included leaves them alone',
    () async {
      final old = AllData.fromJson({
        'accounts': [],
        'expenses': [],
        'incomes': [],
        'categories': [],
      });

      await repository.restoreData(old);

      expect(accounts.isEmpty, isTrue);
      expect(budgets.keys, ['b1']);
      expect(goals.keys, ['g1']);
      expect(rules.keys, ['r1']);
    },
  );

  test('changes still waiting to sync survive a restore', () async {
    await repository.restoreData(await backup());

    expect(outbox.values.single.id, 'm1');
  });

  test('a failed restore puts the old data back', () async {
    final data = await backup();
    // The goal box fails after accounts and budgets were already replaced.
    final broken = AllData(
      accounts: [],
      expenses: data.expenses,
      incomes: data.incomes,
      categories: data.categories,
      budgets: [],
      goals: [_UnwritableGoal()],
    );

    final result = await repository.restoreData(broken);

    expect(result.fold((f) => f, (_) => null), isA<RestoreFailure>());
    expect(accounts.get('a1')!.name, 'Bank');
    expect(budgets.get('b1')!.name, 'Food');
    expect(goals.get('g1')!.name, 'Trip');
  });
}

/// Has no registered adapter, so Hive refuses to write it.
class _UnwritableGoal extends Fake implements GoalModel {
  @override
  String get id => 'bad';
}
