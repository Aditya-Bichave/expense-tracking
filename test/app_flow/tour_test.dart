import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'real_app.dart';

/// Opens every screen of the real app on demo data, in every look.
///
/// The list is the one the web smoke test uses, so a new route is checked in
/// both, plus the screens that need the id of something.
void main() {
  final listed =
      jsonDecode(File('ci/smoke/routes.json').readAsStringSync()) as List;
  final account = DemoData.sampleAccounts.first.id;
  final budget = DemoData.sampleBudgets.first.id;
  final goal = DemoData.sampleGoals.first.id;
  final rule = DemoData.sampleRecurringRules.first.id;
  final expense = DemoData.sampleExpenses.first.id;
  final income = DemoData.sampleIncomes.first.id;
  final routes = [
    for (final route in listed.cast<String>())
      // Guests are sent from the setup to the dashboard.
      if (route != '/setup') route,
    '/accounts/edit_account/$account',
    '/accounts/account_detail/$account',
    '/plan/budget_detail/$budget',
    '/plan/edit_budget/$budget',
    '/plan/goal_detail/$goal',
    '/plan/edit_goal/$goal',
    '/recurring/edit_recurring/$rule',
    '/transactions/edit/$expense',
    '/transactions/edit/$income',
    '/transactions/transaction_detail/$expense',
    '/settings/trash_bin',
    '/settings/about',
  ];

  Future<void> tour(
    WidgetTester tester, {
    required UIMode mode,
    ThemeMode theme = ThemeMode.light,
    Size size = const Size(412, 915),
    double textScale = 1,
  }) async {
    await tester.runAsync(
      () => startRealApp(
        prefs: {
          PrefKeys.setupSkipped: true,
          PrefKeys.uiMode: mode.name,
          PrefKeys.themeMode: theme.name,
        },
      ),
    );
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openApp(tester, '/dashboard', size: size);
    final problems = <String>[];
    for (final route in routes) {
      AppRouter.router.go(route);
      await settle(tester, frames: 6);
      final scrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axis == Axis.vertical,
      );
      if (scrollable.evaluate().isNotEmpty) {
        await tester.drag(
          scrollable.last,
          const Offset(0, -700),
          warnIfMissed: false,
        );
        await settle(tester, frames: 4);
      }
      if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
          tester.screenText.isEmpty) {
        problems.add('$route: still loading');
      }
      // A button behind a bar can be seen through glass, but not pressed.
      final buttons = find.byWidgetPredicate(
        (w) =>
            w is FloatingActionButton &&
            w.onPressed != null &&
            w.key != const ValueKey('batch_fab'),
      );
      if (buttons.evaluate().length !=
          buttons.hitTestable().evaluate().length) {
        final at = tester.getCenter(buttons.last);
        problems.add(
          '$route: a floating button is covered at $at by '
          '${find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data)}',
        );
      }
      final problem = tester.takeException();
      if (problem != null) {
        problems.add('$route: ${'$problem'.split('\n').take(3).join(' ')}');
      }
    }
    await closeApp(tester);
    expect(problems, isEmpty);
  }

  for (final mode in UIMode.values) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'every screen opens in ${mode.name}, ${theme.name}',
        (tester) => tour(tester, mode: mode, theme: theme),
      );
    }
    testWidgets(
      'every screen fits a small phone in ${mode.name}',
      (tester) => tour(tester, mode: mode, size: const Size(320, 640)),
    );
    testWidgets(
      'every screen fits large text in ${mode.name}',
      (tester) => tour(tester, mode: mode, textScale: 1.4),
    );
    testWidgets(
      'every screen fits a wide window in ${mode.name}',
      (tester) => tour(tester, mode: mode, size: const Size(1280, 800)),
    );
  }
}
