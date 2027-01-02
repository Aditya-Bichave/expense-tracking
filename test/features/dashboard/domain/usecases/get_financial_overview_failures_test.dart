import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget_enums.dart';
import 'package:expense_tracker/features/dashboard/domain/usecases/get_financial_overview.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'get_financial_overview_test.dart'
    show
        FakeBudget,
        MockAssetAccountRepository,
        MockBudgetRepository,
        MockExpenseRepository,
        MockGoalRepository,
        MockIncomeRepository,
        MockReportRepository;

/// What the home screen shows when one of its sources fails.
void main() {
  const failure = CacheFailure('disk');
  late MockAssetAccountRepository accounts;
  late MockIncomeRepository income;
  late MockExpenseRepository expenses;
  late MockBudgetRepository budgets;
  late MockGoalRepository goals;
  late MockReportRepository reports;

  AssetAccount account(String id, double balance) => AssetAccount(
    id: id,
    name: 'Wallet',
    type: AssetType.cash,
    currentBalance: balance,
  );
  Goal goal(String id, double saved, [DateTime? target]) => Goal(
    id: id,
    name: id,
    targetAmount: 100,
    targetDate: target,
    status: GoalStatus.active,
    totalSaved: saved,
    createdAt: DateTime(2026),
  );

  setUpAll(() => registerFallbackValue(FakeBudget()));

  setUp(() {
    accounts = MockAssetAccountRepository();
    income = MockIncomeRepository();
    expenses = MockExpenseRepository();
    budgets = MockBudgetRepository();
    goals = MockGoalRepository();
    reports = MockReportRepository();
    when(
      accounts.getAssetAccounts,
    ).thenAnswer((_) async => Right([account('a', 10), account('b', 5)]));
    when(
      () => income.getTotalIncomeForAccount(
        any(),
        startDate: any(named: 'startDate'),
        endDate: any(named: 'endDate'),
      ),
    ).thenAnswer((_) async => const Right(30));
    when(
      () => expenses.getTotalExpensesForAccount(
        any(),
        startDate: any(named: 'startDate'),
        endDate: any(named: 'endDate'),
      ),
    ).thenAnswer((_) async => const Right(20));
    when(budgets.getBudgets).thenAnswer((_) async => const Left(failure));
    when(
      () => goals.getGoals(includeArchived: any(named: 'includeArchived')),
    ).thenAnswer((_) async => const Left(failure));
    when(
      () => reports.getRecentDailySpending(days: any(named: 'days')),
    ).thenAnswer((_) async => const Left(failure));
    when(
      () =>
          reports.getRecentDailyContributions(any(), days: any(named: 'days')),
    ).thenAnswer((_) async => const Left(failure));
  });

  Future<Either<Failure, dynamic>> load() => GetFinancialOverviewUseCase(
    accountRepository: accounts,
    incomeRepository: income,
    expenseRepository: expenses,
    budgetRepository: budgets,
    goalRepository: goals,
    reportRepository: reports,
  )(const GetFinancialOverviewParams());

  test('extras that fail are left out, and the rest is shown', () async {
    final overview = (await load()).getOrElse(() => fail('no overview'));
    expect(overview.netFlow, 10);
    expect(overview.overallBalance, 15);
    expect(overview.accountBalances, {'Wallet': 10, 'Wallet (2)': 5});
    expect(overview.activeBudgetsSummary, isEmpty);
    expect(overview.activeGoalsSummary, isEmpty);
    expect(overview.recentSpendingSparkline, isEmpty);
  });

  test('goals go by progress, then by date, three at most', () async {
    when(
      () => goals.getGoals(includeArchived: any(named: 'includeArchived')),
    ).thenAnswer(
      (_) async => Right([
        goal('later', 50, DateTime(2028)),
        goal('sooner', 50, DateTime(2027)),
        goal('behind', 10),
        goal('ahead', 90),
      ]),
    );
    final overview = (await load()).getOrElse(() => fail('no overview'));
    expect(
      [for (final Goal g in overview.activeGoalsSummary) g.id],
      ['ahead', 'sooner', 'later'],
    );
    expect(overview.recentContributionSparkline, isEmpty);
  });

  test('a budget that cannot be calculated does not hide the others', () async {
    Budget budget(String id) => Budget(
      id: id,
      name: id,
      type: BudgetType.overall,
      targetAmount: 100,
      period: BudgetPeriodType.recurringMonthly,
      createdAt: DateTime(2026),
    );
    when(
      budgets.getBudgets,
    ).thenAnswer((_) async => Right([budget('broken'), budget('fine')]));
    when(
      () => budgets.calculateAmountSpent(
        budget: any(named: 'budget'),
        periodStart: any(named: 'periodStart'),
        periodEnd: any(named: 'periodEnd'),
      ),
    ).thenAnswer((call) async {
      final asked = call.namedArguments[#budget] as Budget;
      return asked.id == 'broken' ? const Left(failure) : const Right(40);
    });
    final overview = (await load()).getOrElse(() => fail('no overview'));
    expect(overview.activeBudgetsSummary.single.budget.id, 'fine');
  });

  for (final source in ['accounts', 'income', 'expenses']) {
    test('without $source there is no overview', () async {
      switch (source) {
        case 'accounts':
          when(
            accounts.getAssetAccounts,
          ).thenAnswer((_) async => const Left(failure));
        case 'income':
          when(
            () => income.getTotalIncomeForAccount(
              any(),
              startDate: any(named: 'startDate'),
              endDate: any(named: 'endDate'),
            ),
          ).thenAnswer((_) async => const Left(failure));
        default:
          when(
            () => expenses.getTotalExpensesForAccount(
              any(),
              startDate: any(named: 'startDate'),
              endDate: any(named: 'endDate'),
            ),
          ).thenThrow(StateError('gone'));
      }
      expect((await load()).isLeft(), isTrue);
    });
  }
}
