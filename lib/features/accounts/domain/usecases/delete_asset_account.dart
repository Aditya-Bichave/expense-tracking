import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/usecases/usecase.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/core/utils/logger.dart';

class DeleteAssetAccountUseCase
    implements UseCase<void, DeleteAssetAccountParams> {
  final AssetAccountRepository repository;
  final RecurringTransactionRepository recurring;

  DeleteAssetAccountUseCase(this.repository, this.recurring);

  @override
  Future<Either<Failure, void>> call(DeleteAssetAccountParams params) async {
    log.info("Executing DeleteAssetAccountUseCase for ID: ${params.id}.");
    // A rule would go on booking to an account that no longer exists.
    final rules = await recurring.getRecurringRules();
    final problem = rules.fold<Failure?>(
      (failure) => failure,
      (all) =>
          all.any(
            (r) => r.accountId == params.id && r.status != RuleStatus.completed,
          )
          ? const ValidationFailure(
              'A recurring transaction uses this account. Change or delete '
              'it first.',
            )
          : null,
    );
    if (problem != null) return Left(problem);
    // Repository implementation now handles the check for linked transactions
    return await repository.deleteAssetAccount(params.id);
  }
}

class DeleteAssetAccountParams extends Equatable {
  final String id;
  const DeleteAssetAccountParams(this.id);
  @override
  List<Object?> get props => [id];
}
