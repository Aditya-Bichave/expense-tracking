import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/budget_performance_report/budget_performance_report_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/goal_progress_report/goal_progress_report_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/income_expense_report/income_expense_report_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/report_filter/report_filter_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/spending_category_report/spending_category_report_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/spending_time_report/spending_time_report_bloc.dart';
import 'package:expense_tracker/features/reports/presentation/pages/budget_performance_page.dart'
    deferred as budget_performance;
import 'package:expense_tracker/features/reports/presentation/pages/goal_progress_page.dart'
    deferred as goal_progress;
import 'package:expense_tracker/features/reports/presentation/pages/income_vs_expense_page.dart'
    deferred as income_vs_expense;
import 'package:expense_tracker/features/reports/presentation/pages/spending_by_category_page.dart'
    deferred as spending_by_category;
import 'package:expense_tracker/features/reports/presentation/pages/spending_over_time_page.dart'
    deferred as spending_over_time;
import 'package:expense_tracker/router/lazy_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

List<RouteBase> reportRoutes(GlobalKey<NavigatorState> navigatorKey) => [
  _reportRoute<SpendingCategoryReportBloc>(
    RouteNames.reportSpendingCategory,
    navigatorKey,
    LazyPage(
      load: spending_by_category.loadLibrary,
      builder: (_) => spending_by_category.SpendingByCategoryPage(),
    ),
  ),
  _reportRoute<SpendingTimeReportBloc>(
    RouteNames.reportSpendingTime,
    navigatorKey,
    LazyPage(
      load: spending_over_time.loadLibrary,
      builder: (_) => spending_over_time.SpendingOverTimePage(),
    ),
  ),
  _reportRoute<IncomeExpenseReportBloc>(
    RouteNames.reportIncomeExpense,
    navigatorKey,
    LazyPage(
      load: income_vs_expense.loadLibrary,
      builder: (_) => income_vs_expense.IncomeVsExpensePage(),
    ),
  ),
  _reportRoute<BudgetPerformanceReportBloc>(
    RouteNames.reportBudgetPerformance,
    navigatorKey,
    LazyPage(
      load: budget_performance.loadLibrary,
      builder: (_) => budget_performance.BudgetPerformancePage(),
    ),
  ),
  _reportRoute<GoalProgressReportBloc>(
    RouteNames.reportGoalProgress,
    navigatorKey,
    LazyPage(
      load: goal_progress.loadLibrary,
      builder: (_) => goal_progress.GoalProgressPage(),
    ),
  ),
];

/// A report page with its own filters. Both blocs are created by the providers,
/// so they are also closed with the page.
GoRoute _reportRoute<B extends StateStreamableSource<Object?>>(
  String name,
  GlobalKey<NavigatorState> navigatorKey,
  Widget page,
) => GoRoute(
  path: name,
  name: name,
  parentNavigatorKey: navigatorKey,
  builder: (context, state) => BlocProvider(
    create: (_) => sl<ReportFilterBloc>(),
    child: BlocProvider<B>(
      create: (context) => sl<B>(param1: context.read<ReportFilterBloc>()),
      child: page,
    ),
  ),
);
