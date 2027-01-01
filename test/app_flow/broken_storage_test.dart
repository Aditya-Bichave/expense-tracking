import 'package:expense_tracker/core/data/demo_data.dart';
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
}
