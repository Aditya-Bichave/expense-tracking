import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/accounts/domain/usecases/add_asset_account.dart';
import 'package:expense_tracker/features/accounts/domain/usecases/update_asset_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAssetAccountRepository extends Mock
    implements AssetAccountRepository {}

void main() {
  late MockAssetAccountRepository repository;
  late AddAssetAccountUseCase addUseCase;
  late UpdateAssetAccountUseCase updateUseCase;

  setUp(() {
    repository = MockAssetAccountRepository();
    addUseCase = AddAssetAccountUseCase(repository);
    updateUseCase = UpdateAssetAccountUseCase(repository);
  });

  const validAccount = AssetAccount(
    id: '1',
    name: 'Valid 123',
    type: AssetType.cash,
    currentBalance: 0,
  );

  const invalidAccount = AssetAccount(
    id: '1',
    name: '   ',
    type: AssetType.cash,
    currentBalance: 0,
  );

  test('AddAssetAccountUseCase fails without a name', () async {
    final result = await addUseCase(AddAssetAccountParams(invalidAccount));

    expect(
      result,
      equals(const Left(ValidationFailure('Account name cannot be empty.'))),
    );
    verifyZeroInteractions(repository);
  });

  test('UpdateAssetAccountUseCase fails without a name', () async {
    final result = await updateUseCase(
      UpdateAssetAccountParams(invalidAccount),
    );

    expect(
      result,
      equals(const Left(ValidationFailure('Account name cannot be empty.'))),
    );
    verifyZeroInteractions(repository);
  });

  test('names with accents, signs and other scripts are fine', () async {
    for (final name in ['Café', 'Food & Travel', 'बचत', 'HDFC – Savings']) {
      final account = AssetAccount(
        id: '1',
        name: name,
        type: AssetType.cash,
        currentBalance: 0,
      );
      when(
        () => repository.addAssetAccount(account),
      ).thenAnswer((_) async => Right(account));
      when(
        () => repository.updateAssetAccount(account),
      ).thenAnswer((_) async => Right(account));

      expect(await addUseCase(AddAssetAccountParams(account)), Right(account));
      expect(
        await updateUseCase(UpdateAssetAccountParams(account)),
        Right(account),
      );
    }
  });

  test('AddAssetAccountUseCase succeeds for valid name', () async {
    when(
      () => repository.addAssetAccount(validAccount),
    ).thenAnswer((_) async => const Right(validAccount));

    final result = await addUseCase(AddAssetAccountParams(validAccount));

    expect(result, equals(const Right(validAccount)));
    verify(() => repository.addAssetAccount(validAccount)).called(1);
  });

  test('UpdateAssetAccountUseCase succeeds for valid name', () async {
    when(
      () => repository.updateAssetAccount(validAccount),
    ).thenAnswer((_) async => const Right(validAccount));

    final result = await updateUseCase(UpdateAssetAccountParams(validAccount));

    expect(result, equals(const Right(validAccount)));
    verify(() => repository.updateAssetAccount(validAccount)).called(1);
  });
}
