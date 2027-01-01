// lib/features/income/data/repositories/income_repository_impl.dart
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:expense_tracker/main.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/income/data/datasources/income_local_data_source.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/income/domain/entities/income.dart';
import 'package:expense_tracker/features/income/domain/repositories/income_repository.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart'; // For Uncategorized
import 'package:expense_tracker/core/sync/outbox_repository.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:uuid/uuid.dart';

class IncomeRepositoryImpl implements IncomeRepository {
  final IncomeLocalDataSource localDataSource;
  final CategoryRepository categoryRepository;
  final OutboxRepository? outboxRepository;
  final Uuid _uuid;

  IncomeRepositoryImpl({
    required this.localDataSource,
    required this.categoryRepository,
    this.outboxRepository,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  // Helper specifically for hydrating a single model after add/update
  Future<Either<Failure, Income>> _hydrateSingleModel(IncomeModel model) async {
    final catResult = await categoryRepository.getCategoryById(
      model.categoryId ?? '',
    );
    return catResult.fold(
      (failure) {
        log.warning(
          "[IncomeRepo._hydrateSingleModel] Failed category lookup for ${model.id}: ${failure.message}",
        );
        return Right(model.toEntity().copyWith(categoryOrNull: () => null));
      },
      (category) {
        if (model.categoryId != null && category == null) {
          log.warning(
            "[IncomeRepo._hydrateSingleModel] Category ID '${model.categoryId}' not found for income ${model.id}.",
          );
        }
        return Right(model.toEntity().copyWith(categoryOrNull: () => category));
      },
    );
  }

  @override
  Future<Either<Failure, Income>> addIncome(Income income) async {
    log.info("[IncomeRepo] Adding income '${income.title}'.");
    try {
      final incomeModel = IncomeModel.fromEntity(income);
      final addedModel = await localDataSource.addIncome(incomeModel);
      log.info(
        "[IncomeRepo] Add successful (ID: ${addedModel.id}). Hydrating category.",
      );
      return await _hydrateSingleModel(addedModel);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e, s) {
      log.severe("[IncomeRepo] Unexpected error adding income: $e\n$s");
      return Left(
        UnexpectedFailure('Unexpected error adding income: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, Income>> updateIncome(Income income) async {
    log.info(
      "[IncomeRepo] Updating income '${income.title}' (ID: ${income.id}).",
    );
    try {
      final incomeModel = IncomeModel.fromEntity(income);
      final updatedModel = await localDataSource.updateIncome(incomeModel);
      log.info(
        "[IncomeRepo] Update successful (ID: ${updatedModel.id}). Hydrating category.",
      );
      return await _hydrateSingleModel(updatedModel);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning("[IncomeRepo] CacheFailure during update: ${e.message}");
      return Left(e);
    } catch (e, s) {
      log.severe("[IncomeRepo] Unexpected error updating income: $e\n$s");
      return Left(
        UnexpectedFailure('Unexpected error updating income: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, Income?>> getIncomeById(String id) async {
    try {
      final model = await localDataSource.getIncomeById(id);
      if (model == null) return const Right(null);
      final hydrated = await _hydrateSingleModel(model);
      return hydrated.map((e) => e);
    } catch (e, s) {
      log.severe("Error getting income by ID $id: $e\n$s");
      return Left(CacheFailure("Error getting income: $e"));
    }
  }

  @override
  Future<Either<Failure, List<IncomeModel>>> getIncomes({
    DateTime? startDate,
    DateTime? endDate,
    String? categoryId,
    String? accountId,
  }) async {
    log.info(
      "[IncomeRepo] Getting income models. Filters: AccID=$accountId, Start=$startDate, End=$endDate, CatID=$categoryId",
    );
    try {
      final incomeModels = await localDataSource.getIncomes(
        startDate: startDate,
        endDate: endDate,
        categoryId: categoryId,
        accountId: accountId,
      );
      log.fine(
        "[IncomeRepo] Retrieved ${incomeModels.length} income models after filtering.",
      );

      incomeModels.sort((a, b) => b.date.compareTo(a.date));

      return Right(incomeModels); // Return models
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning(
        "[IncomeRepo] CacheFailure getting income models: ${e.message}",
      );
      return Left(e);
    } catch (e, s) {
      log.severe("[IncomeRepo] Unexpected error getting income models: $e\n$s");
      return Left(
        UnexpectedFailure(
          'Unexpected error getting income models: ${e.toString()}',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, void>> deleteIncome(String id) async {
    log.info("[IncomeRepo] Soft deleting income (ID: $id).");
    try {
      final existingModel = await localDataSource.getIncomeById(id);
      if (existingModel == null) {
        return const Left(CacheFailure("Income not found."));
      }
      final now = DateTime.now();
      final updatedModel = IncomeModel(
        id: existingModel.id,
        title: existingModel.title,
        amount: existingModel.amount,
        date: existingModel.date,
        accountId: existingModel.accountId,
        notes: existingModel.notes,
        categoryId: existingModel.categoryId,
        categorizationStatusValue: existingModel.categorizationStatusValue,
        confidenceScoreValue: existingModel.confidenceScoreValue,
        isRecurring: existingModel.isRecurring,
        merchantId: existingModel.merchantId,
        deletedAt: now,
      );
      await localDataSource.updateIncome(updatedModel);

      if (outboxRepository != null) {
        await outboxRepository!.add(
          SyncMutationModel(
            id: _uuid.v4(),
            table: 'incomes',
            operation: OpType.update,
            payload: {'id': id, 'deleted_at': now.toUtc().toIso8601String()},
            createdAt: now,
          ),
        );
      }
      log.info("[IncomeRepo] Soft delete successful for ID: $id.");
      return const Right(null);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning(
        "[IncomeRepo] CacheFailure soft deleting income ID $id: ${e.message}",
      );
      return Left(e);
    } catch (e, s) {
      log.severe(
        "[IncomeRepo] Unexpected error soft deleting income ID $id: $e\n$s",
      );
      return Left(
        UnexpectedFailure('Unexpected error deleting income: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> restoreIncome(String id) async {
    log.info("[IncomeRepo] Restoring income (ID: $id).");
    try {
      final existingModel = await localDataSource.getIncomeById(id);
      if (existingModel == null) {
        return const Left(CacheFailure("Income not found."));
      }
      final updatedModel = IncomeModel(
        id: existingModel.id,
        title: existingModel.title,
        amount: existingModel.amount,
        date: existingModel.date,
        accountId: existingModel.accountId,
        notes: existingModel.notes,
        categoryId: existingModel.categoryId,
        categorizationStatusValue: existingModel.categorizationStatusValue,
        confidenceScoreValue: existingModel.confidenceScoreValue,
        isRecurring: existingModel.isRecurring,
        merchantId: existingModel.merchantId,
        deletedAt: null,
      );
      await localDataSource.updateIncome(updatedModel);

      if (outboxRepository != null) {
        final now = DateTime.now();
        await outboxRepository!.add(
          SyncMutationModel(
            id: _uuid.v4(),
            table: 'incomes',
            operation: OpType.update,
            payload: {'id': id, 'deleted_at': null},
            createdAt: now,
          ),
        );
      }
      return const Right(null);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> purgeIncome(String id) async {
    log.info("[IncomeRepo] Purging income (ID: $id).");
    try {
      await localDataSource.deleteIncome(id);

      if (outboxRepository != null) {
        final now = DateTime.now();
        await outboxRepository!.add(
          SyncMutationModel(
            id: _uuid.v4(),
            table: 'incomes',
            operation: OpType.delete,
            payload: {'id': id},
            createdAt: now,
          ),
        );
      }
      return const Right(null);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<IncomeModel>>> listDeletedIncomes() async {
    try {
      final allRaw = await localDataSource.getAllRawIncomes();
      final deleted = allRaw.where((i) => i.deletedAt != null).toList();
      deleted.sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
      return Right(deleted);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> purgeExpiredIncomes(DateTime now) async {
    try {
      final allRaw = await localDataSource.getAllRawIncomes();
      final expiryThreshold = now.subtract(const Duration(days: 30));
      for (final income in allRaw) {
        if (income.deletedAt != null &&
            income.deletedAt!.isBefore(expiryThreshold)) {
          await purgeIncome(income.id);
        }
      }
      return const Right(null);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, double>> getTotalIncomeForAccount(
    String accountId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    log.info(
      "[IncomeRepo] Getting total income for account: $accountId, Start=$startDate, End=$endDate",
    );
    try {
      final allModelsResult = await getIncomes(
        accountId: accountId.isEmpty ? null : accountId,
        startDate: startDate,
        endDate: endDate,
      );

      return await allModelsResult.fold(
        (failure) {
          log.warning(
            "[IncomeRepo] Failed to get models while calculating total for account '$accountId': ${failure.message}",
          );
          return Left(failure);
        },
        (models) {
          double total = models.fold(0.0, (sum, item) => sum + item.amount);
          log.info(
            "[IncomeRepo] Calculated total income for account '$accountId': $total",
          );
          return Right(total);
        },
      );
    } catch (e, s) {
      log.severe(
        "[IncomeRepo] Unexpected error calculating total income for account '$accountId'$e$s",
      );
      return Left(
        UnexpectedFailure('Failed to calculate total income: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> updateIncomeCategorization(
    String incomeId,
    String? categoryId,
    CategorizationStatus status,
    double? confidenceScore,
  ) async {
    log.info(
      "[IncomeRepo] updateIncomeCategorization called for ID: $incomeId, CatID: $categoryId, Status: ${status.name}",
    );
    try {
      final existingModel = await localDataSource.getIncomeById(incomeId);
      if (existingModel == null) {
        log.warning(
          "[IncomeRepo] Income not found for categorization update: $incomeId",
        );
        return const Left(CacheFailure("Income not found."));
      }
      final updatedModel = IncomeModel(
        id: existingModel.id,
        title: existingModel.title,
        amount: existingModel.amount,
        date: existingModel.date,
        accountId: existingModel.accountId,
        notes: existingModel.notes,
        categoryId: categoryId,
        categorizationStatusValue: status.value,
        confidenceScoreValue: confidenceScore,
      );
      await localDataSource.updateIncome(updatedModel);
      log.info(
        "[IncomeRepo] Income categorization updated successfully for ID: $incomeId",
      );
      return const Right(null);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning(
        "[IncomeRepo] CacheFailure during updateIncomeCategorization ID $incomeId: ${e.message}",
      );
      return Left(e);
    } catch (e, s) {
      log.severe(
        "[IncomeRepo] Unexpected error in updateIncomeCategorization ID $incomeId$e$s",
      );
      return Left(
        CacheFailure("Failed to update income categorization: ${e.toString()}"),
      );
    }
  }

  @override
  Future<Either<Failure, int>> reassignIncomesCategory(
    String oldCategoryId,
    String newCategoryId,
  ) async {
    log.info(
      "[IncomeRepo] Reassigning incomes from CatID '$oldCategoryId' to '$newCategoryId'.",
    );
    int updateCount = 0;
    try {
      final allModels = await localDataSource.getIncomes();
      final modelsToUpdate = allModels
          .where((model) => model.categoryId == oldCategoryId)
          .toList();

      if (modelsToUpdate.isEmpty) {
        log.info(
          "[IncomeRepo] No incomes found with category ID '$oldCategoryId'. No reassignment needed.",
        );
        return const Right(0);
      }
      log.info(
        "[IncomeRepo] Found ${modelsToUpdate.length} incomes to reassign.",
      );

      List<Future<void>> updateFutures = [];
      for (final model in modelsToUpdate) {
        final updatedModel = IncomeModel(
          id: model.id,
          title: model.title,
          amount: model.amount,
          date: model.date,
          accountId: model.accountId,
          notes: model.notes,
          categoryId: newCategoryId, // Assign new category ID
          categorizationStatusValue:
              CategorizationStatus.categorized.value, // Mark as categorized
          confidenceScoreValue: null, // Clear confidence
        );
        updateFutures.add(localDataSource.updateIncome(updatedModel));
        updateCount++;
      }
      await Future.wait(updateFutures);

      log.info(
        "[IncomeRepo] Successfully triggered updates for $updateCount incomes from '$oldCategoryId' to '$newCategoryId'.",
      );
      return Right(updateCount);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning(
        "[IncomeRepo] CacheFailure during reassignIncomesCategory: ${e.message}",
      );
      return Left(e);
    } catch (e, s) {
      log.severe(
        "[IncomeRepo] Unexpected error during reassignIncomesCategory$e$s",
      );
      return Left(
        CacheFailure("Failed to reassign income categories: ${e.toString()}"),
      );
    }
  }
}
