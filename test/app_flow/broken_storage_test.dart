import 'package:dartz/dartz.dart' hide State;
import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/budgets/domain/repositories/budget_repository.dart';
import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:expense_tracker/features/categories/domain/entities/user_history_rule.dart';
import 'package:expense_tracker/features/categories/domain/repositories/user_history_repository.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_contribution_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'real_app.dart';

/// On a phone whose storage fails, every screen says so instead of crashing or
/// loading for ever, and nothing that failed is reported as saved.
void main() {
  setUp(startRealApp);

  testWidgets('every screen still opens', (tester) async {
    await openApp(tester, '/dashboard');
    await tester.runAsync(breakStorage);
    final problems = <String>[];
    for (final route in [
      '/transactions',
      '/transactions/add',
      '/transactions/edit/${DemoData.sampleExpenses.first.id}',
      '/transactions/transaction_detail/${DemoData.sampleIncomes.first.id}',
      '/plan',
      '/plan/manage_categories',
      '/plan/add_budget',
      '/plan/budget_detail/${DemoData.sampleBudgets.first.id}',
      '/plan/goal_detail/${DemoData.sampleGoals.first.id}',
      '/accounts',
      '/recurring',
      '/recurring/edit_recurring/${DemoData.sampleRecurringRules.first.id}',
      '/groups',
      '/settings/trash_bin',
      '/analysis',
      '/add-expense-wizard',
      for (final report in [
        'spending_category',
        'spending_time',
        'income_expense',
        'budget_performance',
        'goal_progress',
      ])
        '/dashboard/$report',
      '/dashboard',
    ]) {
      await tester.go(route);
      if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
        problems.add('$route: still loading');
      }
      final problem = tester.takeException();
      if (problem != null) problems.add('$route: $problem'.split('\n').first);
      if (tester.screenText.contains(RegExp('Error:.*Error|Failure|Hive'))) {
        problems.add('$route: shows ${tester.screenText}');
      }
    }
    await closeApp(tester);
    expect(problems, isEmpty);
  });

  testWidgets('what cannot be saved is not lost silently', (tester) async {
    await openApp(tester, '/transactions/add');
    await tester.fill('Title / Description', 'Lamp');
    await tester.fill('Amount', '20');
    await tester.tapOn(find.byType(DropdownButtonFormField<String>));
    await tester.tapOn('Cash Wallet');
    await tester.tapOn('Select Category');
    await tester.tapOn('Shopping');
    await tester.runAsync(breakStorage);
    await tester.tapOn(const ValueKey('button_transactionForm_submit'));
    expect(find.text('Lamp'), findsWidgets);
    expect(find.textContaining('Could not save transaction'), findsOneWidget);

    const submit = ValueKey('button_submit');
    await tester.go('/plan/add_goal');
    await tester.fill('Goal Name', 'Boat');
    await tester.fill('Target Amount', '900');
    await tester.tapOn(submit);
    expect(find.textContaining('Failed to add goal'), findsOneWidget);

    await tester.go('/plan/add_budget');
    await tester.fill('Budget Name', 'Fun');
    await tester.fill('Target Amount', '90');
    await tester.tapOn(submit);
    expect(find.textContaining('Failed to add budget'), findsOneWidget);

    await tester.go('/plan/manage_categories/add_category');
    await tester.fill('Category Name', 'Plants');
    await tester.tapOn(submit);
    expect(find.text('Plants'), findsOneWidget);

    await tester.go('/accounts/add_account');
    await tester.fill('Account Name', 'Jar');
    await tester.tapOn(const ValueKey('button_accountForm_submit'));
    expect(find.textContaining('Could not save account'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('changing what is on the screen fails with a message', (
    tester,
  ) async {
    await openApp(tester, '/recurring');
    await tester.go('/plan');
    await tester.go('/transactions');
    await tester.runAsync(breakStorage);
    await tester.tapOn(const ValueKey('button_categorization_confirm'));
    expect(find.text('Coffee'), findsOneWidget);
    await tester.drag(find.text('Bus Fare'), const Offset(-500, 0));
    await settle(tester);
    await tester.tapOn('Delete');
    expect(find.textContaining('Load failed'), findsOneWidget);
    await tester.go('/recurring');
    await tester.tapOn(find.byTooltip('Pause'));
    expect(find.textContaining('went wrong'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('no repository throws', (tester) async {
    await tester.runAsync(() async {
      final expense = DemoData.sampleExpenses.first.toEntity();
      final income = DemoData.sampleIncomes.first.toEntity();
      final account = DemoData.sampleAccounts.first.toEntity(0);
      final budget = DemoData.sampleBudgets.first.toEntity();
      final goal = DemoData.sampleGoals.first.toEntity();
      final contribution = DemoData.sampleContributions.first.toEntity();
      final rule = DemoData.sampleRecurringRules.first.toEntity();
      final now = DateTime.now();
      await breakStorage();
      final expenses = sl<ExpenseRepository>();
      final incomes = sl<IncomeRepository>();
      final accounts = sl<AssetAccountRepository>();
      final budgets = sl<BudgetRepository>();
      final goals = sl<GoalRepository>();
      final contributions = sl<GoalContributionRepository>();
      final rules = sl<RecurringTransactionRepository>();
      final history = sl<UserHistoryRepository>();
      const status = CategorizationStatus.categorized;
      final results = <Future<Either<Failure, Object?>>>[
        expenses.getExpenses(),
        expenses.getExpenseById('x'),
        expenses.addExpense(expense),
        expenses.updateExpense(expense),
        expenses.deleteExpense('x'),
        expenses.restoreExpense('x'),
        expenses.purgeExpense('x'),
        expenses.listDeletedExpenses(),
        expenses.purgeExpiredExpenses(now),
        expenses.getTotalExpensesForAccount('x'),
        expenses.getExpenseSummary(),
        expenses.updateExpenseCategorization('x', 'food', status, 1),
        expenses.reassignExpensesCategory('food', 'other'),
        incomes.getIncomes(),
        incomes.getIncomeById('x'),
        incomes.addIncome(income),
        incomes.updateIncome(income),
        incomes.deleteIncome('x'),
        incomes.restoreIncome('x'),
        incomes.purgeIncome('x'),
        incomes.listDeletedIncomes(),
        incomes.purgeExpiredIncomes(now),
        incomes.getTotalIncomeForAccount('x'),
        incomes.updateIncomeCategorization('x', 'salary', status, 1),
        incomes.reassignIncomesCategory('salary', 'other'),
        accounts.getAssetAccounts(),
        accounts.addAssetAccount(account),
        accounts.updateAssetAccount(account),
        accounts.deleteAssetAccount('x'),
        budgets.getBudgets(),
        budgets.getBudgetById('x'),
        budgets.addBudget(budget),
        budgets.updateBudget(budget),
        budgets.deleteBudget('x'),
        budgets.calculateAmountSpent(
          budget: budget,
          periodStart: now,
          periodEnd: now,
        ),
        goals.getGoals(),
        goals.getGoalById('x'),
        goals.addGoal(goal),
        goals.updateGoal(goal),
        goals.archiveGoal('x'),
        goals.deleteGoal('x'),
        contributions.getAllContributions(),
        contributions.getContributionsForGoal('x'),
        contributions.addContribution(contribution),
        contributions.updateContribution(contribution),
        contributions.deleteContribution('x'),
        contributions.auditGoalTotals(),
        rules.getRecurringRules(),
        rules.getRecurringRuleById('x'),
        rules.addRecurringRule(rule),
        rules.updateRecurringRule(rule),
        rules.deleteRecurringRule('x'),
        rules.getAuditLogsForRule('x'),
        history.findRule(RuleType.description, 'coffee'),
      ];
      for (final (i, result) in (await Future.wait(results)).indexed) {
        expect(result.isLeft(), isTrue, reason: 'operation $i: $result');
      }
    });
  });
}
