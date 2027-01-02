import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/core/auth/session_cubit.dart';
import 'package:expense_tracker/core/auth/session_state.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/features/dashboard/domain/entities/financial_overview.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/glass/glass_home.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/features/savings/presentation/pages/savings_lab_page.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _Savings extends MockCubit<SavingsState> implements SavingsCubit {}

class _Plan extends MockCubit<SubscriptionState> implements SubscriptionCubit {}

class _Backup extends MockCubit<CloudBackupState> implements CloudBackupCubit {}

class _Session extends MockCubit<SessionState> implements SessionCubit {}

void main() {
  final now = DateTime(2026, 6, 20, 15);
  TransactionEntity charge(DateTime date, double amount, String title) =>
      TransactionEntity(
        id: '$title$date',
        type: TransactionType.expense,
        title: title,
        amount: amount,
        date: date,
      );
  final snapshot = const SavingsEngine().build(
    now: now,
    transactions: [
      TransactionEntity(
        id: 'salary',
        type: TransactionType.income,
        title: 'Salary',
        amount: 3000,
        date: DateTime(2026, 6),
      ),
      for (final month in [4, 5, 6])
        charge(DateTime(2026, month, 5), 15, 'Streamflix'),
    ],
    rules: const [],
    goals: const [],
    balance: 9000,
  );

  final themes = AppTheme.buildTheme(UIMode.glass, AppTheme.glassElectric);

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    SavingsSnapshot? data,
    bool isPro = false,
    bool isDemo = false,
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final savings = _Savings();
    whenListen(
      savings,
      const Stream<SavingsState>.empty(),
      initialState: SavingsState(snapshot: data),
    );
    final plan = _Plan();
    whenListen(
      plan,
      const Stream<SubscriptionState>.empty(),
      initialState: SubscriptionState(isPro: isPro),
    );
    final backup = _Backup();
    when(() => backup.state).thenReturn(const CloudBackupState());
    final session = _Session();
    whenListen(
      session,
      const Stream<SessionState>.empty(),
      initialState: SessionUnauthenticated(),
    );
    await pumpWidgetWithProviders(
      tester: tester,
      widget: page,
      theme: brightness == Brightness.light ? themes.light : themes.dark,
      settingsState: SettingsState(isInDemoMode: isDemo),
      settle: false,
      blocProviders: [
        BlocProvider<SavingsCubit>.value(value: savings),
        BlocProvider<SubscriptionCubit>.value(value: plan),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<CloudBackupCubit>.value(value: backup),
      ],
    );
    await tester.pump(const Duration(seconds: 3));
  }

  final home = GlassHome(
    overview: const FinancialOverview(
      totalIncome: 3000,
      totalExpenses: 15,
      netFlow: 2985,
      overallBalance: 9000,
      accounts: [],
      accountBalances: {},
      activeBudgetsSummary: [],
      activeGoalsSummary: [],
      recentSpendingSparkline: [],
      recentContributionSparkline: [],
    ),
    onOpenTransaction: (_, _) {},
    onRefresh: () async {},
  );

  for (final (name, size, scale, brightness) in [
    ('small phone', const Size(320, 568), 1.0, Brightness.light),
    ('phone with large text', const Size(390, 844), 2.0, Brightness.dark),
    ('desktop', const Size(1440, 900), 1.0, Brightness.light),
  ]) {
    testWidgets('home and Savings Lab fit a $name', (tester) async {
      for (final page in [home, const SavingsLabPage()]) {
        await pump(
          tester,
          page,
          data: snapshot,
          isPro: true,
          size: size,
          textScale: scale,
          brightness: brightness,
        );
        final list = find.byType(Scrollable).first;
        for (var i = 0; i < 8; i++) {
          await tester.drag(list, const Offset(0, -500));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('home shows what is safe to spend today', (tester) async {
    await pump(tester, home, data: snapshot);
    expect(find.byKey(const ValueKey('glass_home')), findsOneWidget);
    expect(find.textContaining('271.36'), findsOneWidget); // 2985 / 11 days
  });

  testWidgets('home works before anything is known', (tester) async {
    await pump(tester, home);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the paid tools show for Pro and in the demo only', (
    tester,
  ) async {
    const tall = Size(390, 4000);
    await pump(tester, const SavingsLabPage(), data: snapshot, size: tall);
    expect(find.text('See Pro'), findsOneWidget);
    expect(find.byType(WhatIfPlanner), findsNothing);
    expect(find.text('Streamflix'), findsNothing);

    await pump(
      tester,
      const SavingsLabPage(),
      data: snapshot,
      size: tall,
      isPro: true,
    );
    expect(find.text('See Pro'), findsNothing);
    expect(find.byType(WhatIfPlanner), findsOneWidget);
    expect(find.text('Streamflix'), findsOneWidget);

    await pump(
      tester,
      const SavingsLabPage(),
      data: snapshot,
      size: tall,
      isDemo: true,
    );
    expect(find.byType(WhatIfPlanner), findsOneWidget);
  });
}
