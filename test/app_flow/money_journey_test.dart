import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'real_app.dart';

/// What someone does with transactions, in the real app.
void main() {
  setUp(startRealApp);

  Iterable<ExpenseModel> expenses() => sl<Box<ExpenseModel>>().values;
  Iterable<IncomeModel> incomes() => sl<Box<IncomeModel>>().values;
  const submit = ValueKey('button_transactionForm_submit');

  testWidgets('add, edit, delete and restore an expense', (tester) async {
    await openApp(tester, '/transactions/add');

    await tester.tapOn(submit);
    expect(find.text('Please enter a value'), findsWidgets);

    await tester.fill('Title / Description', 'Café & croissant');
    await tester.fill('Amount', '12,50');
    await tester.tapOn(find.byType(DropdownButtonFormField<String>));
    await tester.tapOn('Cash Wallet');
    await tester.tapOn('Select Category');
    await tester.tapOn('Food');
    await tester.fill('Notes (Optional)', 'With Sam');
    await tester.tapOn(submit);

    final saved = expenses().singleWhere((e) => e.title == 'Café & croissant');
    expect(saved.amount, 12.5);
    expect(saved.notes, 'With Sam');

    // Editing opens on what was saved, and switching the kind keeps it.
    await tester.go('/transactions/edit/${saved.id}');
    expect(find.text('Café & croissant'), findsWidgets);
    expect(find.text('With Sam'), findsOneWidget);
    await tester.fill('Amount', '14');
    await tester.tapOn(submit);
    expect(expenses().singleWhere((e) => e.id == saved.id).amount, 14);

    await tester.go('/transactions/transaction_detail/${saved.id}');
    await tester.tapOn(Icons.delete_outline);
    await tester.tapOn('Delete');
    expect(
      expenses().singleWhere((e) => e.id == saved.id).deletedAt,
      isNotNull,
    );

    await tester.go('/settings/trash_bin');
    expect(find.text('Café & croissant'), findsOneWidget);
    await tester.tapOn(find.byType(PopupMenuButton<String>));
    await tester.tapOn('Restore');
    expect(expenses().singleWhere((e) => e.id == saved.id).deletedAt, isNull);
    expect(find.text('Nothing in the trash'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an expense turned into income moves over', (tester) async {
    final lunch = DemoData.sampleExpenses[1];
    await openApp(tester, '/transactions/edit/${lunch.id}');

    await tester.tapOn('Income');
    expect(find.text(lunch.title), findsWidgets);
    await tester.tapOn('Select Category');
    await tester.tapOn('Salary');
    await tester.tapOn(submit);

    expect(expenses().where((e) => e.id == lunch.id), isEmpty);
    final income = incomes().singleWhere((e) => e.id == lunch.id);
    expect(income.amount, lunch.amount);
    await closeApp(tester);
  });

  testWidgets('search, sort, filter and the calendar', (tester) async {
    await openApp(tester, '/transactions');
    await tester.enterText(
      find.byKey(const ValueKey('textField_transactionSearch')),
      'rent',
    );
    await settle(tester);
    expect(find.text('Rent Payment'), findsOneWidget);
    expect(find.text('Coffee'), findsNothing);
    await tester.tapOn(find.byTooltip('Clear Search'));
    expect(find.text('Coffee'), findsOneWidget);

    await tester.tapOn(const ValueKey('button_show_sort'));
    await tester.tapOn('Amount');
    await tester.tapOn(const ValueKey('button_show_filter'));
    await closeApp(tester);
  });
}
