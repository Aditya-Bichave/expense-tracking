import 'package:expense_tracker/features/reports/presentation/bloc/report_filter/report_filter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'real_app.dart';

/// The reports with data, a comparison, filters and the export menu.
void main() {
  setUp(startRealApp);

  /// The demo entries are from the last 30 days, this month may have none yet.
  Future<void> showLastMonths(WidgetTester tester) async {
    if (find.byTooltip('Filters').evaluate().isEmpty) {
      fail('@@ ${tester.screenText}');
    }
    tester
        .element(find.byTooltip('Filters'))
        .read<ReportFilterBloc>()
        .add(
          UpdateReportFilters(
            startDate: DateTime.now().subtract(const Duration(days: 40)),
            endDate: DateTime.now(),
          ),
        );
    await settle(tester);
  }

  Future<void> export(WidgetTester tester) async {
    await tester.tapOn(find.byTooltip('Export Report'));
    await tester.tapOn(find.textContaining('CSV'));
  }

  testWidgets('spending by category', (tester) async {
    await openApp(tester, '/dashboard/spending_category');
    await showLastMonths(tester);
    expect(find.text('Rent'), findsWidgets);
    await tester.tapOn(find.byTooltip('Show Bar Chart'));
    await tester.tapOn(find.byTooltip('Compare Period'));
    await export(tester);
    await tester.tapOn(find.byTooltip('Filters'));
    await tester.tapOn('All Types');
    await tester.tapOn('Expenses Only');
    await tester.tapOn('All Accounts');
    await tester.tapOn('Cash Wallet');
    await tester.tapOn('OK');
    await tester.tapOn('All Categories');
    await tester.tapOn('Food');
    await tester.tapOn('OK');
    await tester.tapOn('Apply Filters');
    expect(find.text('Rent'), findsNothing);
    await tester.tapOn(find.byTooltip('Filters'));
    await tester.tapOn('Clear All');
    await closeApp(tester);
  });

  testWidgets('spending over time', (tester) async {
    await openApp(tester, '/dashboard/spending_time');
    await showLastMonths(tester);
    await tester.tapOn(find.byTooltip('Compare Period'));
    for (final step in ['Weekly', 'Monthly', 'Daily']) {
      await tester.tapOn(find.byTooltip('Change Granularity'));
      await tester.tapOn(step);
    }
    await export(tester);
    await closeApp(tester);
  });

  testWidgets('income against expenses', (tester) async {
    await openApp(tester, '/dashboard/income_expense');
    await showLastMonths(tester);
    await tester.tapOn(find.byTooltip('Compare Period'));
    await tester.tapOn(find.byTooltip('Change Period Aggregation'));
    await tester.tapOn('Yearly');
    expect(find.text('Net Flow'), findsOneWidget);
    await export(tester);
    await closeApp(tester);
  });

  testWidgets('budgets and goals', (tester) async {
    await openApp(tester, '/dashboard/budget_performance');
    await showLastMonths(tester);
    await tester.tapOn(find.byTooltip('Compare to Previous Period'));
    await export(tester);
    await tester.go('/dashboard/goal_progress');
    await tester.tapOn(find.byTooltip('Show Pacing'));
    await export(tester);
    await closeApp(tester);
  });
}
