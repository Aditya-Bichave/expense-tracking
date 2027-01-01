import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/features/transactions/domain/usecases/get_transactions_usecase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavingsState extends Equatable {
  const SavingsState({this.snapshot, this.failed = false, this.quietGoal = 3});

  /// Null until the first load is done.
  final SavingsSnapshot? snapshot;
  final bool failed;

  /// How many no-spend days a week the user aims for.
  final int quietGoal;

  SavingsState copyWith({
    SavingsSnapshot? snapshot,
    bool? failed,
    int? quietGoal,
  }) => SavingsState(
    snapshot: snapshot ?? this.snapshot,
    failed: failed ?? this.failed,
    quietGoal: quietGoal ?? this.quietGoal,
  );

  @override
  List<Object?> get props => [snapshot, failed, quietGoal];
}

/// Keeps the [SavingsSnapshot] current as the user's data changes.
class SavingsCubit extends Cubit<SavingsState> {
  SavingsCubit({
    required GetTransactionsUseCase getTransactions,
    required RecurringTransactionRepository recurring,
    required GoalRepository goals,
    required AssetAccountRepository accounts,
    required Stream<DataChangedEvent> dataChanges,
    required SharedPreferences prefs,
    SavingsEngine engine = const SavingsEngine(),
    DateTime Function() now = DateTime.now,
  }) : _getTransactions = getTransactions,
       _recurring = recurring,
       _goals = goals,
       _accounts = accounts,
       _prefs = prefs,
       _engine = engine,
       _now = now,
       super(SavingsState(quietGoal: prefs.getInt(_quietGoalKey) ?? 3)) {
    _changes = dataChanges.listen((_) => unawaited(load()));
  }

  static const _quietGoalKey = 'savings_quiet_goal';

  final GetTransactionsUseCase _getTransactions;
  final RecurringTransactionRepository _recurring;
  final GoalRepository _goals;
  final AssetAccountRepository _accounts;
  final SharedPreferences _prefs;
  final SavingsEngine _engine;
  final DateTime Function() _now;
  late final StreamSubscription<DataChangedEvent> _changes;

  Future<void>? _running;
  bool _again = false;

  /// Changes that arrive during a load start one more when it is done, so the
  /// last state shown always includes them.
  Future<void> load() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _loadUntilCurrent().whenComplete(() => _running = null);
  }

  Future<void> _loadUntilCurrent() async {
    do {
      _again = false;
      await _loadOnce();
    } while (_again && !isClosed);
  }

  Future<void> _loadOnce() async {
    try {
      final now = _now();
      final (transactions, rules, goals, accounts) = await (
        _getTransactions(
          GetTransactionsParams(
            startDate: now.addDays(-SavingsEngine.historyDays),
          ),
        ),
        _recurring.getRecurringRules(),
        _goals.getGoals(),
        _accounts.getAssetAccounts(),
      ).wait;
      final snapshot = _engine.build(
        now: now,
        transactions: _valueOf(transactions),
        rules: _valueOf(rules),
        goals: _valueOf(goals),
        balance: _valueOf(
          accounts,
        ).fold<double>(0, (sum, a) => sum + a.currentBalance),
      );
      if (!isClosed) emit(state.copyWith(snapshot: snapshot, failed: false));
    } catch (e, s) {
      log.severe('[SavingsCubit] Load failed: $e\n$s');
      if (!isClosed) emit(state.copyWith(failed: true));
    }
  }

  static T _valueOf<T>(Either<Failure, T> result) =>
      result.fold((failure) => throw StateError(failure.message), (v) => v);

  Future<void> setQuietGoal(int days) async {
    final goal = days.clamp(1, 7);
    emit(state.copyWith(quietGoal: goal));
    await _prefs.setInt(_quietGoalKey, goal);
  }

  @override
  Future<void> close() {
    _changes.cancel();
    return super.close();
  }
}
