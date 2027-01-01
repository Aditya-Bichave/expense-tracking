import 'package:dartz/dartz.dart' show Either, Right;
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/presentation/pages/add_edit_account_page.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget.dart';
import 'package:expense_tracker/features/budgets/domain/repositories/budget_repository.dart';
import 'package:expense_tracker/features/budgets/presentation/pages/add_edit_budget_page.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/categories/presentation/pages/add_edit_category_screen.dart';
import 'package:expense_tracker/features/expenses/domain/entities/expense.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/goals/presentation/pages/add_edit_goal_page.dart';
import 'package:expense_tracker/features/goals/presentation/pages/goal_detail_page.dart';
import 'package:expense_tracker/features/income/domain/entities/income.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/presentation/pages/add_edit_recurring_rule_page.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/transactions/presentation/pages/add_edit_transaction_page.dart';
import 'package:expense_tracker/features/transactions/presentation/pages/transaction_detail_page.dart';
import 'package:expense_tracker/router/entity_loader.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Pages for one existing record, named by an id in the path.

Widget editBudgetPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramId]!;
  return EntityLoader<Budget>(
    key: ValueKey(id),
    id: id,
    extra: state.extra,
    idOf: (budget) => budget.id,
    load: sl<BudgetRepository>().getBudgetById,
    builder: (budget) => AddEditBudgetPage(initialBudget: budget),
  );
}

Widget editGoalPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramId]!;
  return EntityLoader<Goal>(
    key: ValueKey(id),
    id: id,
    extra: state.extra,
    idOf: (goal) => goal.id,
    load: sl<GoalRepository>().getGoalById,
    builder: (goal) => AddEditGoalPage(initialGoal: goal),
  );
}

Widget editCategoryPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramId]!;
  return EntityLoader<Category>(
    key: ValueKey(id),
    id: id,
    extra: state.extra,
    idOf: (category) => category.id,
    load: sl<CategoryRepository>().getCategoryById,
    builder: (category) => AddEditCategoryScreen(initialCategory: category),
  );
}

Widget editRecurringRulePage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramId]!;
  return EntityLoader<RecurringRule>(
    key: ValueKey(id),
    id: id,
    extra: state.extra,
    idOf: (rule) => rule.id,
    load: sl<RecurringTransactionRepository>().getRecurringRuleById,
    builder: (rule) => AddEditRecurringRulePage(initialRule: rule),
  );
}

Widget editTransactionPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramTransactionId]!;
  return EntityLoader<TransactionEntity>(
    key: ValueKey(id),
    id: id,
    extra: switch (state.extra) {
      final Expense expense => TransactionEntity.fromExpense(expense),
      final Income income => TransactionEntity.fromIncome(income),
      final other => other,
    },
    idOf: (transaction) => transaction.id,
    load: _loadTransaction,
    builder: (transaction) =>
        AddEditTransactionPage(initialTransactionData: transaction),
  );
}

Future<Either<Failure, TransactionEntity?>> _loadTransaction(String id) async {
  final expense = (await sl<ExpenseRepository>().getExpenseById(
    id,
  )).fold((_) => null, (expense) => expense);
  if (expense != null) return Right(TransactionEntity.fromExpense(expense));
  return (await sl<IncomeRepository>().getIncomeById(id)).map(
    (income) => income == null ? null : TransactionEntity.fromIncome(income),
  );
}

/// The remaining pages load a missing record themselves.

Widget transactionDetailPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramTransactionId]!;
  return TransactionDetailPage(
    transactionId: id,
    transaction: _matching<TransactionEntity>(state.extra, id, (t) => t.id),
  );
}

Widget editAccountPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramAccountId]!;
  return AddEditAccountPage(
    accountId: id,
    account: _matching<AssetAccount>(state.extra, id, (a) => a.id),
  );
}

Widget goalDetailPage(BuildContext context, GoRouterState state) {
  final id = state.pathParameters[RouteNames.paramId]!;
  return GoalDetailPage(
    goalId: id,
    initialGoal: _matching<Goal>(state.extra, id, (g) => g.id),
  );
}

T? _matching<T extends Object>(
  Object? extra,
  String id,
  String Function(T) idOf,
) {
  if (extra is T && idOf(extra) == id) return extra;
  if (extra != null) log.warning('[Router] Ignoring extra that is not $T $id');
  return null;
}
