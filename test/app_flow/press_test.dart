import 'package:expense_tracker/core/constants/pref_keys.dart';
import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/router.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'real_app.dart';

/// Presses everything that can be pressed, one thing at a time, and expects
/// that nothing breaks and that there is a way on from wherever it leads.
void main() {
  final buttons = find
      .byWidgetPredicate(
        (w) =>
            w is InkResponse && w.onTap != null ||
            w is GestureDetector && w.onTap != null ||
            w is CupertinoSwitch && w.onChanged != null,
      )
      .hitTestable();

  Future<void> press(
    WidgetTester tester,
    List<String> routes, {
    UIMode mode = UIMode.glass,
  }) async {
    await tester.runAsync(
      () => startRealApp(
        prefs: {PrefKeys.setupSkipped: true, PrefKeys.uiMode: mode.name},
      ),
    );
    await openApp(tester, '/dashboard', size: const Size(430, 1400));
    final problems = <String>{};

    Iterable<NavigatorState> navigators() => find
        .byType(Navigator)
        .evaluate()
        .map((e) => (e as StatefulElement).state as NavigatorState)
        .toList();

    /// Whether a dialog, sheet or menu is open.
    bool popupOpen() {
      var open = false;
      for (final navigator in navigators()) {
        navigator.popUntil((route) {
          open = open || route is PopupRoute;
          return true;
        });
      }
      return open;
    }

    Future<void> openPage(String route) async {
      for (final navigator in navigators()) {
        if (navigator.mounted) {
          navigator.popUntil((route) => route is! PopupRoute);
        }
      }
      AppRouter.router.go(route == '/settings' ? '/accounts' : '/settings');
      await settle(tester, frames: 3);
      AppRouter.router.go(route);
      await settle(tester, frames: 6);
    }

    /// Presses button number [i]; false if there are not that many.
    Future<bool> pressButton(String where, int i) async {
      final all = buttons.evaluate().toList();
      if (i >= all.length) return false;
      final label = find
          .descendant(
            of: find.byElementPredicate((e) => e == all[i]),
            matching: find.byType(RichText),
          )
          .evaluate()
          .map((e) => (e.widget as RichText).text.toPlainText())
          .join(' ');
      await tester.tapAt(tester.getCenter(buttons.at(i)));
      await settle(tester, frames: 5);
      final problem = tester.takeException();
      if (problem != null) {
        problems.add('$where, button $i "$label": $problem'.split('\n').first);
      }
      return true;
    }

    for (final route in routes) {
      for (var i = 0; i < 80; i++) {
        await openPage(route);
        if (!await pressButton(route, i)) break;
        if (!popupOpen()) continue;
        // And everything in the dialog, sheet or menu that opened.
        for (var j = 0; j < 30; j++) {
          if (j > 0) {
            await openPage(route);
            await pressButton(route, i);
          }
          if (!popupOpen()) break;
          if (!await pressButton('$route, popup of button $i', j)) break;
        }
      }
    }
    await closeApp(tester);
    expect(problems, isEmpty);
  }

  for (final mode in UIMode.values) {
    testWidgets(
      'the home screen in ${mode.name}',
      (tester) => press(tester, ['/dashboard'], mode: mode),
    );
  }

  for (final routes in [
    ['/transactions', '/groups', '/plan', '/accounts', '/recurring'],
    ['/analysis', '/savings-lab', '/upgrade'],
    ['/transactions/add', '/plan/add_budget', '/plan/add_goal'],
    ['/plan/manage_categories', '/recurring/add_recurring'],
    [
      '/plan/budget_detail/${DemoData.sampleBudgets.first.id}',
      '/plan/goal_detail/${DemoData.sampleGoals.first.id}',
    ],
    [
      '/dashboard/spending_category',
      '/dashboard/spending_time',
      '/dashboard/income_expense',
      '/dashboard/budget_performance',
      '/dashboard/goal_progress',
    ],
    ['/settings'],
  ]) {
    testWidgets(routes.join(', '), (tester) => press(tester, routes));
  }
}
