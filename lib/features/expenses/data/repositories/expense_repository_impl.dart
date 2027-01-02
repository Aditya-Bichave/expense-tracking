import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/analytics/domain/entities/expense_summary.dart';
import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:expense_tracker/features/expenses/data/datasources/expense_local_data_source.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/domain/entities/expense.dart';
import 'package:expense_tracker/features/expenses/domain/repositories/expense_repository.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/categories/domain/repositories/category_repository.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';

class ExpenseRepositoryImpl implements ExpenseRepository {
  final ExpenseLocalDataSource localDataSource;
  final CategoryRepository categoryRepository;

  ExpenseRepositoryImpl({
    required this.localDataSource,
    required this.categoryRepository,
  });

  Future<Either<Failure, Expense>> _hydrateSingleModel(
    ExpenseModel model,
  ) async {
    // Helper to hydrate category
    Category? category;
    if (model.categoryId != null) {
      final categoryResult = await categoryRepository.getCategoryById(
        model.categoryId!,
      );
      category = categoryResult.fold((l) => null, (r) => r);
    }
    return Right(
      model.toEntity().copyWith(
        category: category,
        categoryOrNull: () => category, // Explicitly set category
      ),
    );
  }

  @override
  Future<Either<Failure, Expense>> addExpense(Expense expense) async {
    log.info(
      "[ExpenseRepo] Adding expense: ${expense.title} (ID: ${expense.id})",
    );
    try {
      final model = ExpenseModel.fromEntity(expense);
      await localDataSource.addExpense(model);
      log.info("[ExpenseRepo] Expense added locally.");
      return await _hydrateSingleModel(model);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning("[ExpenseRepo] CacheFailure adding expense: ${e.message}");
      return Left(e);
    } catch (e, s) {
      log.severe("[ExpenseRepo] Unexpected error adding expense: $e\n$s");
      return Left(
        UnexpectedFailure('Unexpected error adding expense: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, Expense>> updateExpense(Expense expense) async {
    log.info("[ExpenseRepo] Updating expense: ${expense.id}");
    try {
      final model = ExpenseModel.fromEntity(expense);
      await localDataSource.updateExpense(model);
      log.info("[ExpenseRepo] Update successful (ID: ${model.id}).");
      return await _hydrateSingleModel(model);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning("[ExpenseRepo] CacheFailure updating expense: ${e.message}");
      return Left(e);
    } catch (e, s) {
      log.severe("[ExpenseRepo] Unexpected error updating expense: $e\n$s");
      return Left(
        UnexpectedFailure('Unexpected error updating expense: ${e.toString()}'),
      );
    }
  }

  @override
  Future<Either<Failure, Expense?>> getExpenseById(String id) async {
    try {
      final model = await localDataSource.getExpenseById(id);
      if (model == null) return const Right(null);
      final hydratedResult = await _hydrateSingleModel(model);
      return hydratedResult;
    } catch (e, s) {
      log.severe("Error getting expense by ID $id: $e\n$s");
      return Left(CacheFailure("Error getting expense: $e"));
    }
  }

  @override
  Future<Either<Failure, List<ExpenseModel>>> getExpenses({
    DateTime? startDate,
    DateTime? endDate,
    String? categoryId,
    String? accountId,
  }) async {
    log.info("[ExpenseRepo] Getting expense models. Filters: AccID=$accountId");
    try {
      final expenseModels = await localDataSource.getExpenses(
        startDate: startDate,
        endDate: endDate,
        categoryId: categoryId,
        accountId: accountId,
      );
      expenseModels.sort((a, b) => b.date.compareTo(a.date));
      return Right(expenseModels);
    } on CacheFailure catch (e, s) {
      log.severe("Exception in repository: $e\n$s");
      log.warning(
        "[ExpenseRepo] CacheFailure getting expense models: ${e.message}",
      );
      return Left(e);
    } catch (e, s) {
      log.severe(
        "[ExpenseRepo] Unexpected error getting expense models: $e\n$s",
      );
      return Left(
        UnexpectedFailure(
          'Unexpected error getting expense models: ${e.toString()}',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, void>> deleteExpense(String id) async {
    try {
      final existing = await localDataSource.getExpenseById(id);
      if (existing == null) {
        return const Left(CacheFailure("Expense not found"));
      }
      final now = DateTime.now();
      final updatedModel = existing.withDeletedAt(now);
      await localDataSource.updateExpense(updatedModel);
      return const Right(null);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> restoreExpense(String id) async {
    try {
      final existing = await localDataSource.getExpenseById(id);
      if (existing == null) {
        return const Left(CacheFailure("Expense not found"));
      }
      final updatedModel = existing.withDeletedAt(null);
      await localDataSource.updateExpense(updatedModel);
      return const Right(null);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> purgeExpense(String id) async {
    try {
      await localDataSource.deleteExpense(id);
      return const Right(null);
    } on CacheFailure catch (e) {
      return Left(e);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ExpenseModel>>> listDeletedExpenses() async {
    try {
      final allRaw = await localDataSource.getAllRawExpenses();
      final deleted = allRaw.where((e) => e.deletedAt != null).toList();
      deleted.sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
      return Right(deleted);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> purgeExpiredExpenses(DateTime now) async {
    try {
      final allRaw = await localDataSource.getAllRawExpenses();
      final expiryThreshold = now.subtract(const Duration(days: 30));
      for (final expense in allRaw) {
        if (expense.deletedAt != null &&
            expense.deletedAt!.isBefore(expiryThreshold)) {
          await purgeExpense(expense.id);
        }
      }
      return const Right(null);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, double>> getTotalExpensesForAccount(
    String accountId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final allModelsResult = await getExpenses(
        accountId: accountId.isEmpty ? null : accountId,
        startDate: startDate,
        endDate: endDate,
      );
      return await allModelsResult.fold((failure) => Left(failure), (models) {
        double total = models.fold(0.0, (sum, item) => sum + item.amount);
        return Right(total);
      });
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, ExpenseSummary>> getExpenseSummary({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final modelsResult = await getExpenses(
        startDate: startDate,
        endDate: endDate,
      );
      if (modelsResult.isLeft()) {
        return await modelsResult.fold(
          (l) => Left(l),
          (_) => const Left(CacheFailure()),
        );
      }
      final expenseModels = modelsResult.getOrElse(() => []);

      final categoriesResult = await categoryRepository.getAllCategories();
      final categoryMap = categoriesResult.fold(
        (l) => <String, Category>{},
        (cats) => {for (var c in cats) c.id: c},
      );

      double total = 0;
      Map<String, double> categoryTotals = {};
      for (var model in expenseModels) {
        total += model.amount;
        final categoryName =
            categoryMap[model.categoryId]?.name ?? Category.uncategorized.name;
        categoryTotals.update(
          categoryName,
          (v) => v + model.amount,
          ifAbsent: () => model.amount,
        );
      }
      final sorted = Map.fromEntries(
        categoryTotals.entries.toList()
          ..sort((e1, e2) => e2.value.compareTo(e1.value)),
      );
      return Right(
        ExpenseSummary(totalExpenses: total, categoryBreakdown: sorted),
      );
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateExpenseCategorization(
    String expenseId,
    String? categoryId,
    CategorizationStatus status,
    double? confidenceScore,
  ) async {
    try {
      final existing = await localDataSource.getExpenseById(expenseId);
      if (existing == null) {
        return const Left(CacheFailure("Expense not found"));
      }

      final updated = existing.withCategory(
        categoryId,
        status,
        confidenceScore,
      );
      await localDataSource.updateExpense(updated);
      return const Right(null);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> reassignExpensesCategory(
    String oldId,
    String newId,
  ) async {
    try {
      final all = await localDataSource.getExpenses();
      int updatedCount = 0;
      List<Future<void>> futures = [];
      for (var m in all) {
        if (m.categoryId == oldId) {
          final updated = m.withCategory(
            newId,
            newId == Category.uncategorized.id
                ? CategorizationStatus.uncategorized
                : CategorizationStatus.categorized,
          );
          futures.add(localDataSource.updateExpense(updated));
          updatedCount++;
        }
      }
      if (updatedCount == 0) return const Right(0);

      await Future.wait(futures);
      return Right(updatedCount);
    } catch (e) {
      return Left(UnexpectedFailure(e.toString()));
    }
  }
}
