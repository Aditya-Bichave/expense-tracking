import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/budgets/data/models/budget_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/goals/data/models/goal_model.dart';
import 'package:expense_tracker/features/recurring_transactions/data/models/recurring_rule_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'real_app.dart';

/// Budgets, goals, categories, recurring entries and accounts, in the real app.
void main() {
  setUp(startRealApp);

  const submit = ValueKey('button_submit');
  Iterable<T> all<T>() => sl<Box<T>>().values;

  testWidgets('a budget for some categories', (tester) async {
    await openApp(tester, '/plan/add_budget');
    await tester.tapOn(submit);
    expect(find.text('Please correct the errors.'), findsOneWidget);

    await tester.fill('Budget Name', 'Weekend fun');
    await tester.fill('Target Amount', '120');
    await tester.tapOn('Overall Monthly');
    await tester.tapOn('Category Specific');
    await tester.tapOn('Select Categories *');
    await tester.tapOn('Entertainment');
    await tester.tapOn('CONFIRM');
    await tester.tapOn('Recurring Monthly');
    await tester.tapOn('One-Time Period');
    await tester.tapOn('Start Date *');
    await tester.tapOn('OK');
    await tester.tapOn('End Date *');
    await tester.tapOn('OK');
    await tester.tapOn(submit);

    final saved = all<BudgetModel>().singleWhere(
      (b) => b.name == 'Weekend fun',
    );
    expect(saved.targetAmount, 120);
    expect(saved.categoryIds, ['entertainment']);

    await tester.go('/plan/budget_detail/${saved.id}');
    expect(find.text('Applies to:'), findsOneWidget);
    await tester.tapOn(const ValueKey('button_edit'));
    await tester.fill('Target Amount', '150');
    await tester.tapOn(submit);
    expect(
      all<BudgetModel>().singleWhere((b) => b.id == saved.id).targetAmount,
      150,
    );

    await tester.go('/plan/budget_detail/${saved.id}');
    await tester.tapOn(const ValueKey('button_delete'));
    await tester.tapOn('Delete');
    expect(all<BudgetModel>().where((b) => b.id == saved.id), isEmpty);
    await closeApp(tester);
  });

  testWidgets('the months of a recurring budget', (tester) async {
    await openApp(
      tester,
      '/plan/budget_detail/${DemoData.sampleBudgets.last.id}',
    );
    await tester.tapOn(const ValueKey('button_prev_month'));
    await tester.tapOn(const ValueKey('button_next_month'));
    await tester.tapOn(const ValueKey('button_prev_month'));
    // Last month or this one, the demo purchases are in the 30 days before now.
    if (find.text('Weekly Groceries').evaluate().isNotEmpty) {
      await tester.tapOn('Weekly Groceries');
      expect(find.text('Edit Transaction'), findsOneWidget);
    }
    await closeApp(tester);
  });

  testWidgets('a goal, a contribution and its removal', (tester) async {
    await openApp(tester, '/plan/add_goal');
    await tester.tapOn(submit);
    expect(find.text('Please correct the errors.'), findsOneWidget);
    await tester.fill('Goal Name', 'New bike');
    await tester.fill('Target Amount', '600');
    await tester.tapOn('Target Date (Optional)');
    await tester.tapOn('OK');
    await tester.tapOn('Goal Icon');
    await tester.tapOn(const ValueKey('button_select'));
    await tester.fill('Description / Notes (Optional)', 'A blue one');
    await tester.tapOn(submit);
    final goal = all<GoalModel>().singleWhere((g) => g.name == 'New bike');
    expect(goal.targetAmount, 600);

    await tester.go('/plan/goal_detail/${goal.id}');
    expect(find.text('No contributions logged yet.'), findsOneWidget);
    const log = ValueKey('button_submit_contribution');
    await tester.tapOn(const ValueKey('fab_add_contribution'));
    await tester.tapOn(log);
    await tester.fill('Amount Contributed', '200');
    await tester.fill('Note (Optional)', 'Birthday money');
    await tester.tapOn(log);
    expect(find.text('33%'), findsOneWidget);

    await tester.tapOn('List');
    await tester.tapOn('Birthday money');
    await tester.fill('Amount Contributed', '300');
    await tester.tapOn(log);
    expect(find.text('50%'), findsOneWidget);

    await tester.tapOn('Birthday money');
    await tester.tapOn('Delete');
    expect(
      all<GoalContributionModel>().where((c) => c.goalId == goal.id),
      isEmpty,
    );
    expect(find.text('0%'), findsOneWidget);

    await tester.tapOn(const ValueKey('button_edit'));
    await tester.fill('Goal Name', 'Used bike');
    await tester.tapOn(submit);
    expect(all<GoalModel>().map((g) => g.name), contains('Used bike'));
    await tester.go('/plan/goal_detail/${goal.id}');
    await tester.tapOn(const ValueKey('button_archive'));
    await tester.tapOn('Archive');
    await closeApp(tester);
  });

  testWidgets('an own category', (tester) async {
    await openApp(tester, '/plan/manage_categories');
    await tester.tapOn(const ValueKey('fab_add_custom'));
    await tester.tapOn(submit);
    expect(find.text('Please correct the errors in the form.'), findsOneWidget);
    await tester.fill('Category Name', 'Plants');
    await tester.tapOn('Icon');
    await tester.tapOn(const ValueKey('button_select'));
    await tester.tapOn('Color');
    await tester.tapOn('Select');
    await tester.tapOn(submit);
    final saved = all<CategoryModel>().singleWhere((c) => c.name == 'Plants');
    expect(find.text('Plants'), findsOneWidget);

    await tester.tapOn(ValueKey('button_edit_${saved.id}'));
    await tester.fill('Category Name', 'House plants');
    await tester.tapOn(submit);
    expect(find.text('House plants'), findsOneWidget);

    await tester.tapOn(ValueKey('button_delete_${saved.id}'));
    await tester.tapOn('Delete');
    expect(find.text('House plants'), findsNothing);
    await tester.tapOn('Income');
    expect(find.text('Salary'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a recurring entry', (tester) async {
    await openApp(tester, '/recurring');
    await tester.tapOn(find.byTooltip('Add Recurring Transaction'));
    await tester.tapOn('Save');
    await tester.fill('Description', 'Gym');
    await tester.fill('Amount', '30');
    await tester.tapOn('Select Account');
    await tester.tapOn('Cash Wallet');
    await tester.tapOn('Select Category');
    await tester.tapOn('Entertainment');
    for (final frequency in ['Weekly', 'Yearly', 'Daily']) {
      await tester.tapOn(
        find.ancestor(
          of: find.text('Frequency'),
          matching: find.byType(InputDecorator),
        ),
      );
      await tester.tapOn(frequency);
    }
    await tester.tapOn('Never');
    await tester.tapOn('After a number of times');
    await tester.fill('Number of Occurrences', '12');
    await tester.tapOn('Save');
    final gym = all<RecurringRuleModel>().singleWhere(
      (r) => r.description == 'Gym',
    );
    expect((gym.amount, gym.totalOccurrences), (30, 12));
    await closeApp(tester);
  });

  testWidgets('pausing and editing a recurring entry', (tester) async {
    await openApp(tester, '/recurring');
    final netflix = all<RecurringRuleModel>().singleWhere(
      (r) => r.description == 'Netflix Subscription',
    );
    await tester.tapOn(find.byTooltip('Pause'));
    expect(find.byTooltip('Resume'), findsOneWidget);
    await tester.tapOn(find.byTooltip('Resume'));
    await tester.tapOn('Netflix Subscription');
    await tester.fill('Amount', '19.99');
    await tester.tapOn('Save');
    expect(
      all<RecurringRuleModel>().singleWhere((r) => r.id == netflix.id).amount,
      19.99,
    );
    await closeApp(tester);
  });

  testWidgets('accounts', (tester) async {
    await openApp(tester, '/accounts');
    await tester.tapOn('Add Asset Account');
    const save = ValueKey('button_accountForm_submit');
    await tester.fill('Account Name', 'Holiday jar');
    await tester.tapOn(save);
    final jar = all<AssetAccountModel>().singleWhere(
      (a) => a.name == 'Holiday jar',
    );
    await tester.go('/accounts');
    await tester.tapOn('Holiday jar');
    await tester.tapOn(find.byTooltip('Delete Account'));
    await tester.tapOn('Delete');
    expect(all<AssetAccountModel>().where((a) => a.id == jar.id), isEmpty);
    expect(find.text('Holiday jar'), findsNothing);

    // One that is still used stays, and says why.
    await tester.tapOn('Main Checking');
    await tester.tapOn(find.byTooltip('Delete Account'));
    await tester.tapOn('Delete');
    expect(find.textContaining('recurring transaction uses'), findsOneWidget);
    expect(
      all<AssetAccountModel>().map((a) => a.name),
      contains('Main Checking'),
    );
    await closeApp(tester);
  });
}
