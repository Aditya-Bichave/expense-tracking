import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/presentation/widgets/expense_card.dart';
import 'package:expense_tracker/features/goals/data/models/goal_contribution_model.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/report_filter/report_filter_bloc.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/router.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'real_app.dart';

/// The less common ways through the app: suggestions, touching charts, and
/// going from a chart to the entries behind it.
void main() {
  const submit = ValueKey('button_transactionForm_submit');
  Iterable<T> all<T>() => sl<Box<T>>().values;
  String here() => AppRouter.router.state.uri.toString();

  group('an entry without a category', () {
    setUp(startRealApp);

    Future<void> enter(WidgetTester tester, String title) async {
      await openApp(tester, '/transactions/add');
      await tester.fill('Title / Description', title);
      await tester.fill('Amount', '8');
      await tester.tapOn(find.byType(DropdownButtonFormField<String>));
      await tester.tapOn('Cash Wallet');
      await tester.tapOn(submit);
    }

    testWidgets('takes the suggested one', (tester) async {
      await enter(tester, 'Coffee');
      expect(find.text("Did you mean 'Food'?"), findsOneWidget);
      await tester.tapOn('No, pick myself');
      await tester.tapOn('Select Existing');
      expect(find.text('Please select a category manually.'), findsOneWidget);
      await tester.tapOn(submit);
      await tester.tapOn('Yes, use it');
      expect(
        all<ExpenseModel>().singleWhere((e) => e.amount == 8).categoryId,
        'food',
      );
      await closeApp(tester);
    });

    testWidgets('gets a new one', (tester) async {
      await enter(tester, 'Zither strings');
      await tester.tapOn('Create New');
      await tester.fill('Category Name', 'Music');
      await tester.tapOn(const ValueKey('button_submit'));
      final music = all<CategoryModel>().singleWhere((c) => c.name == 'Music');
      expect(
        all<ExpenseModel>().singleWhere((e) => e.amount == 8).categoryId,
        music.id,
      );
      await closeApp(tester);
    });
  });

  group('lists', () {
    setUp(startRealApp);

    testWidgets('another category, a day, and opening an entry', (
      tester,
    ) async {
      await openApp(tester, '/transactions');
      await tester.tapOn('Change');
      await tester.tapOn('Shopping');
      expect(
        all<ExpenseModel>().singleWhere((e) => e.title == 'Coffee').categoryId,
        'shopping',
      );
      await tester.tapOn(const ValueKey('button_toggle_view'));
      for (final format in ['2 Weeks', 'Week', 'Month']) {
        await tester.tapOn(format);
      }
      final day = all<ExpenseModel>()
          .singleWhere((e) => e.title == 'Gas Refill')
          .date;
      if (day.month != DateTime.now().month) {
        await tester.tapOn(Icons.chevron_left);
      }
      // Days of the months next to it may be there as well.
      final cells = find.text('${day.day}');
      await tester.tapOn(day.day < 15 ? cells.first : cells.last);
      expect(find.text('Gas Refill'), findsOneWidget);
      expect(find.text('Coffee'), findsNothing);
      await tester.tapOn(const ValueKey('button_toggle_view'));
      await tester.tapOn('Gas Refill');
      expect(here(), contains('/transactions/edit/'));
      expect(find.text('Gas Refill'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('a contribution is corrected, then removed', (tester) async {
      final contribution = all<GoalContributionModel>().first;
      int count() => all<GoalContributionModel>().length;
      final before = count();
      await openApp(tester, '/plan/goal_detail/${contribution.goalId}');
      await tester.tapOn('List');
      await tester.drag(find.byType(Dismissible).first, const Offset(-500, 0));
      await settle(tester);
      await tester.tapOn('Cancel');
      expect(count(), before);
      await tester.drag(find.byType(Dismissible).first, const Offset(-500, 0));
      await settle(tester);
      await tester.tapOn('Delete');
      expect(count(), before - 1);
      await closeApp(tester);
    });
  });

  for (final mode in [UIMode.glass, UIMode.quantum, UIMode.aether]) {
    group('charts in ${mode.name}', () {
      setUp(
        () => startRealApp(
          prefs: {PrefKeys.setupSkipped: true, PrefKeys.uiMode: mode.name},
        ),
      );

      testWidgets('answer to touch and lead to the entries', (tester) async {
        final led = <String>{};
        await openApp(tester, '/dashboard');
        for (final report in [
          'spending_category',
          'spending_time',
          'income_expense',
          'budget_performance',
          'goal_progress',
        ]) {
          await tester.go('/dashboard/$report');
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
          final charts = find.byWidgetPredicate(
            (w) => w is LineChart || w is BarChart || w is PieChart,
          );
          final bars = find.byTooltip('Show Bar Chart');
          if (bars.evaluate().isNotEmpty) await tester.tapOn(bars);
          for (final at in [0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.75]) {
            if (charts.evaluate().isEmpty) break;
            final box = tester.getRect(charts.first);
            await tester.tapAt(
              Offset(box.left + box.width * at, box.top + box.height * 0.7),
            );
            await settle(tester, frames: 4);
            if (!here().contains(report)) {
              led.add(report);
              if (report == 'spending_time') {
                // Only the entries of that day.
                expect(find.byType(ExpenseCard), findsWidgets);
                expect(find.text('Coffee'), findsNothing);
              }
              break;
            }
          }
          expect(tester.takeException(), isNull, reason: report);
        }
        expect(led, containsAll(['spending_time', 'goal_progress']));
        await closeApp(tester);
      });
    });
  }
}
