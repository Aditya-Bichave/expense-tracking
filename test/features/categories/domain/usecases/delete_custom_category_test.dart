import 'package:expense_tracker/core/data/demo_data.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget.dart';
import 'package:expense_tracker/features/budgets/domain/repositories/budget_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/categories/domain/usecases/delete_custom_category.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockCategoryRepository extends Mock implements CategoryRepository {}

class MockExpenseRepository extends Mock implements ExpenseRepository {}

class MockIncomeRepository extends Mock implements IncomeRepository {}

class _Budgets extends Mock implements BudgetRepository {}

class _Rules extends Mock implements RecurringTransactionRepository {}

void main() {
  late DeleteCustomCategoryUseCase useCase;
  late MockCategoryRepository mockCategoryRepository;
  late MockExpenseRepository mockExpenseRepository;
  late MockIncomeRepository mockIncomeRepository;

  final budget = DemoData.sampleBudgets.first.toEntity();
  final rule = DemoData.sampleRecurringRules.first.toEntity();
  late _Budgets budgets;
  late _Rules rules;

  setUpAll(() {
    registerFallbackValue(budget);
    registerFallbackValue(rule);
  });

  setUp(() {
    budgets = _Budgets();
    rules = _Rules();
    when(budgets.getBudgets).thenAnswer((_) async => const Right([]));
    when(rules.getRecurringRules).thenAnswer((_) async => const Right([]));
    mockCategoryRepository = MockCategoryRepository();
    mockExpenseRepository = MockExpenseRepository();
    mockIncomeRepository = MockIncomeRepository();
    useCase = DeleteCustomCategoryUseCase(
      mockCategoryRepository,
      mockExpenseRepository,
      mockIncomeRepository,
      budgets,
      rules,
    );
  });

  const tParams = DeleteCustomCategoryParams(
    categoryId: 'cat1',
    fallbackExpenseCategoryId: 'default_expense',
    fallbackIncomeCategoryId: 'default_income',
  );

  test('should delete category and reassign transactions', () async {
    // Arrange
    when(
      () => mockExpenseRepository.reassignExpensesCategory(any(), any()),
    ).thenAnswer((_) async => const Right(5));
    when(
      () => mockIncomeRepository.reassignIncomesCategory(any(), any()),
    ).thenAnswer((_) async => const Right(2));
    when(
      () => mockCategoryRepository.deleteCustomCategory(any(), any()),
    ).thenAnswer((_) async => const Right(null));

    // Act
    final result = await useCase(tParams);

    // Assert
    expect(result, const Right(null));
    verify(
      () => mockExpenseRepository.reassignExpensesCategory(
        'cat1',
        'default_expense',
      ),
    ).called(1);
    verify(
      () => mockIncomeRepository.reassignIncomesCategory(
        'cat1',
        'default_income',
      ),
    ).called(1);
    verify(
      () => mockCategoryRepository.deleteCustomCategory(
        'cat1',
        'default_expense',
      ),
    ).called(1);
  });

  test(
    'should fail gracefully if income reassignment fails (no rollback)',
    () async {
      // Arrange
      when(
        () => mockExpenseRepository.reassignExpensesCategory(any(), any()),
      ).thenAnswer((_) async => const Right(5));
      when(
        () => mockIncomeRepository.reassignIncomesCategory(any(), any()),
      ).thenAnswer((_) async => const Left(CacheFailure("Fail")));

      // Act
      final result = await useCase(tParams);

      // Assert
      expect(result, const Left(CacheFailure("Fail")));
      // Verify expense reassignment happened once
      verify(
        () => mockExpenseRepository.reassignExpensesCategory(
          'cat1',
          'default_expense',
        ),
      ).called(1);
      // Verify NO rollback called (swapped IDs)
      verifyNever(
        () => mockExpenseRepository.reassignExpensesCategory(
          'default_expense',
          'cat1',
        ),
      );
      // Verify deletion didn't happen
      verifyNever(
        () => mockCategoryRepository.deleteCustomCategory(any(), any()),
      );
    },
  );

  test('budgets and recurring entries move along', () async {
    when(
      () => mockExpenseRepository.reassignExpensesCategory(any(), any()),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => mockIncomeRepository.reassignIncomesCategory(any(), any()),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => mockCategoryRepository.deleteCustomCategory(any(), any()),
    ).thenAnswer((_) async => const Right(null));
    when(budgets.getBudgets).thenAnswer(
      (_) async => Right([
        budget.copyWith(categoryIds: ['cat1', 'food', 'default_expense']),
        budget.copyWith(categoryIds: ['food']),
      ]),
    );
    when(
      () => budgets.updateBudget(any()),
    ).thenAnswer((_) async => Right(budget));
    when(rules.getRecurringRules).thenAnswer(
      (_) async => Right([
        rule.copyWith(
          categoryId: 'cat1',
          transactionType: TransactionType.expense,
        ),
        rule.copyWith(
          categoryId: 'cat1',
          transactionType: TransactionType.income,
        ),
        rule.copyWith(categoryId: 'food'),
      ]),
    );
    when(
      () => rules.updateRecurringRule(any()),
    ).thenAnswer((_) async => const Right(null));

    expect((await useCase(tParams)).isRight(), isTrue);

    final changed =
        verify(() => budgets.updateBudget(captureAny())).captured.single
            as Budget;
    expect(changed.categoryIds, ['default_expense', 'food']);
    expect(
      verify(
        () => rules.updateRecurringRule(captureAny()),
      ).captured.cast<RecurringRule>().map((r) => r.categoryId),
      ['default_expense', 'default_income'],
    );
  });
}
