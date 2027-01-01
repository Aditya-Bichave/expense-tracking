import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/transactions/domain/usecases/get_transactions_usecase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AnalysisState extends Equatable {
  const AnalysisState({this.data, this.failed = false});

  /// Null until the first load is done.
  final AnalysisData? data;
  final bool failed;

  @override
  List<Object?> get props => [data, failed];
}

/// Reads what the analyses need, and again whenever it changes.
class AnalysisCubit extends Cubit<AnalysisState> {
  AnalysisCubit({
    required GetTransactionsUseCase getTransactions,
    required AssetAccountRepository accounts,
    required Stream<DataChangedEvent> changes,
    DateTime Function() now = DateTime.now,
  }) : _getTransactions = getTransactions,
       _accounts = accounts,
       _now = now,
       super(const AnalysisState()) {
    _changes = changes.listen((_) => unawaited(load()));
  }

  final GetTransactionsUseCase _getTransactions;
  final AssetAccountRepository _accounts;
  final DateTime Function() _now;
  late final StreamSubscription<DataChangedEvent> _changes;
  int _loads = 0;

  Future<void> load() async {
    final load = ++_loads;
    AnalysisState next;
    try {
      final now = _now();
      final (transactions, accounts) = await (
        _getTransactions(
          GetTransactionsParams(
            // One month more, to compare the oldest one with.
            startDate: DateTime(
              now.year,
              now.month - AnalysisData.monthsBack - 1,
            ),
          ),
        ),
        _accounts.getAssetAccounts(),
      ).wait;
      next = AnalysisState(
        data: AnalysisData(
          now: now,
          transactions: transactions.fold(
            (f) => throw StateError('$f'),
            (t) => t,
          ),
          balance: accounts
              .fold((f) => throw StateError('$f'), (a) => a)
              .fold(0, (sum, account) => sum + account.currentBalance),
        ),
      );
    } catch (e, s) {
      log.severe('[AnalysisCubit] Load failed: $e\n$s');
      next = AnalysisState(data: state.data, failed: true);
    }
    // A newer load has newer data.
    if (!isClosed && load == _loads) emit(next);
  }

  @override
  Future<void> close() {
    unawaited(_changes.cancel());
    return super.close();
  }
}
