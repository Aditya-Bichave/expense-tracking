import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/accounts/domain/usecases/delete_asset_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAssetAccountRepository extends Mock
    implements AssetAccountRepository {}

class MockRecurring extends Mock implements RecurringTransactionRepository {}

RecurringRule rule(RuleStatus status) => RecurringRule(
  id: 'r',
  amount: 10,
  description: 'Rent',
  categoryId: 'c',
  accountId: '1',
  transactionType: TransactionType.expense,
  frequency: Frequency.monthly,
  interval: 1,
  startDate: DateTime(2026),
  endConditionType: EndConditionType.never,
  status: status,
  nextOccurrenceDate: DateTime(2026),
  occurrencesGenerated: 0,
);

void main() {
  late MockRecurring recurring;
  late DeleteAssetAccountUseCase useCase;
  late MockAssetAccountRepository mockRepository;

  setUp(() {
    mockRepository = MockAssetAccountRepository();
    recurring = MockRecurring();
    when(
      () => recurring.getRecurringRules(),
    ).thenAnswer((_) async => const Right([]));
    useCase = DeleteAssetAccountUseCase(mockRepository, recurring);
  });

  const tAccountId = '1';

  test('should call deleteAssetAccount on repository', () async {
    // arrange
    when(
      () => mockRepository.deleteAssetAccount(tAccountId),
    ).thenAnswer((_) async => const Right(null));

    // act
    final result = await useCase(const DeleteAssetAccountParams(tAccountId));

    // assert
    expect(result, const Right(null));
    verify(() => mockRepository.deleteAssetAccount(tAccountId));
    verifyNoMoreInteractions(mockRepository);
  });

  test('keeps an account that a recurring rule still books to', () async {
    when(
      () => recurring.getRecurringRules(),
    ).thenAnswer((_) async => Right([rule(RuleStatus.paused)]));

    final result = await useCase(const DeleteAssetAccountParams(tAccountId));

    expect(result.isLeft(), true);
    verifyNever(() => mockRepository.deleteAssetAccount(any()));
  });

  test('a rule that has ended does not hold the account', () async {
    when(
      () => recurring.getRecurringRules(),
    ).thenAnswer((_) async => Right([rule(RuleStatus.completed)]));
    when(
      () => mockRepository.deleteAssetAccount(tAccountId),
    ).thenAnswer((_) async => const Right(null));

    final result = await useCase(const DeleteAssetAccountParams(tAccountId));

    expect(result, const Right(null));
  });

  test('should return failure when repository fails', () async {
    // arrange
    when(
      () => mockRepository.deleteAssetAccount(tAccountId),
    ).thenAnswer((_) async => Left(CacheFailure()));

    // act
    final result = await useCase(const DeleteAssetAccountParams(tAccountId));

    // assert
    expect(result.isLeft(), true);
    verify(() => mockRepository.deleteAssetAccount(tAccountId));
  });
}
