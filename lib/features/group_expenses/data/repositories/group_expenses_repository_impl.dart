import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/network/connectivity_ext.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/core/sync/outbox_repository.dart';
import 'package:expense_tracker/core/sync/sync_service.dart';
import 'package:expense_tracker/features/group_expenses/data/datasources/group_expenses_local_data_source.dart';
import 'package:expense_tracker/features/group_expenses/data/datasources/group_expenses_remote_data_source.dart';
import 'package:expense_tracker/features/group_expenses/data/models/group_expense_model.dart';
import 'package:expense_tracker/features/group_expenses/domain/entities/group_expense.dart';
import 'package:expense_tracker/features/group_expenses/domain/repositories/group_expenses_repository.dart';

class GroupExpensesRepositoryImpl implements GroupExpensesRepository {
  final GroupExpensesLocalDataSource _localDataSource;
  final GroupExpensesRemoteDataSource _remoteDataSource;
  final OutboxRepository _outboxRepository;
  final SyncService _syncService;
  final Connectivity _connectivity;

  GroupExpensesRepositoryImpl({
    required GroupExpensesLocalDataSource localDataSource,
    required GroupExpensesRemoteDataSource remoteDataSource,
    required OutboxRepository outboxRepository,
    required SyncService syncService,
    required Connectivity connectivity,
  }) : _localDataSource = localDataSource,
       _remoteDataSource = remoteDataSource,
       _outboxRepository = outboxRepository,
       _syncService = syncService,
       _connectivity = connectivity;

  @override
  Future<Either<Failure, GroupExpense>> addExpense(GroupExpense expense) async {
    try {
      final model = GroupExpenseModel.fromEntity(expense);
      await _localDataSource.saveExpense(model);

      await _queueChange(expense.id, OpType.create, model.toJson());

      return Right(expense);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, GroupExpense>> updateExpense(
    GroupExpense expense,
  ) async {
    try {
      final model = GroupExpenseModel.fromEntity(expense);
      await _localDataSource.saveExpense(model);

      await _queueChange(expense.id, OpType.update, model.toJson());

      return Right(expense);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteExpense(String expenseId) async {
    try {
      await _localDataSource.deleteExpense(expenseId);

      await _queueChange(expenseId, OpType.delete, {'id': expenseId});

      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  Future<void> _queueChange(
    String expenseId,
    OpType operation,
    Map<String, dynamic> payload,
  ) async {
    await _outboxRepository.add(
      SyncMutationModel(
        id: expenseId,
        table: 'expenses',
        operation: operation,
        payload: payload,
        createdAt: DateTime.now(),
      ),
    );
    if ((await _connectivity.checkConnectivity()).isOnline) {
      unawaited(_syncService.processOutbox());
    }
  }

  @override
  Future<Either<Failure, List<GroupExpense>>> getExpenses(
    String groupId,
  ) async {
    try {
      final models = _localDataSource.getExpenses(groupId);
      return Right([for (final e in models) e.toEntity()]);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> syncExpenses(String groupId) async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      if (!connectivityResult.isOnline) {
        return const Right(null);
      }

      final remoteExpenses = await _remoteDataSource.getExpenses(groupId);
      // Records with changes still waiting to be sent are newer here than on
      // the server, so neither their content nor their deletion is undone.
      final pending = {
        for (final item in _outboxRepository.getPendingItems())
          item.payload['id'] as String? ?? item.id,
      };
      final remoteIds = {for (final e in remoteExpenses) e.id};
      for (final local in _localDataSource.getExpenses(groupId)) {
        if (!remoteIds.contains(local.id) && !pending.contains(local.id)) {
          await _localDataSource.deleteExpense(local.id);
        }
      }
      await _localDataSource.saveExpenses([
        for (final remote in remoteExpenses)
          if (!pending.contains(remote.id)) remote,
      ]);

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
