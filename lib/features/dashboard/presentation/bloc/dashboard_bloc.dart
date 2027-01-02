import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/core/error/failure_extensions.dart';
import 'package:expense_tracker/features/dashboard/domain/entities/financial_overview.dart';
import 'package:expense_tracker/features/dashboard/domain/usecases/get_financial_overview.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
// Import TransactionEntity for recent list

part 'dashboard_event.dart';
part 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  final GetFinancialOverviewUseCase _getFinancialOverviewUseCase;
  late final StreamSubscription<DataChangedEvent> _dataChangeSubscription;

  // Keep track of current filters (even if only monthly used currently)
  DateTime? _currentStartDate;
  DateTime? _currentEndDate;
  bool _reloadAfterLoad = false;

  DashboardBloc({
    required GetFinancialOverviewUseCase getFinancialOverviewUseCase,
    required Stream<DataChangedEvent> dataChangeStream,
  }) : _getFinancialOverviewUseCase = getFinancialOverviewUseCase,
       super(DashboardInitial()) {
    on<LoadDashboard>(_onLoadDashboard);
    on<_DataChanged>(_onDataChanged);
    on<ResetState>(_onResetState); // Add Handler

    _dataChangeSubscription = dataChangeStream.listen(
      (event) {
        if (event.type == DataChangeType.system &&
            event.reason == DataChangeReason.reset) {
          log.info(
            "[DashboardBloc] System Reset event received. Adding ResetState.",
          );
          add(const ResetState());
        } else if (event.type == DataChangeType.account ||
            event.type == DataChangeType.expense ||
            event.type == DataChangeType.income ||
            event.type == DataChangeType.budget ||
            event.type == DataChangeType.goal ||
            event.type == DataChangeType.goalContribution ||
            event.type == DataChangeType.category ||
            event.type == DataChangeType.settings) {
          log.info(
            "[DashboardBloc] Relevant DataChangedEvent: $event. Triggering reload.",
          );
          add(const _DataChanged());
        }
      },
      onError: (error, stackTrace) {
        log.severe(
          "[DashboardBloc] Error in dataChangeStream listener: $error",
        );
      },
    );
    log.info("[DashboardBloc] Initialized and subscribed to data changes.");
  }

  void _onResetState(ResetState event, Emitter<DashboardState> emit) {
    log.info("[DashboardBloc] Resetting state to initial.");
    emit(DashboardInitial());
    add(const LoadDashboard()); // Trigger initial load after reset
  }

  // ... (rest of handlers remain the same) ...
  Future<void> _onDataChanged(
    _DataChanged event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is DashboardLoading) {
      // The load under way may have read the data before this change, so it
      // has to be followed by another one.
      _reloadAfterLoad = true;
      return;
    }
    add(const LoadDashboard(forceReload: true));
  }

  Future<void> _onLoadDashboard(
    LoadDashboard event,
    Emitter<DashboardState> emit,
  ) async {
    log.info(
      "[DashboardBloc] Received LoadDashboard event (forceReload: ${event.forceReload}). Current state: ${state.runtimeType}",
    );

    // Set default date range to current month if not provided
    final now = DateTime.now();
    final startDate = event.startDate ?? DateTime(now.year, now.month, 1);
    final endDate =
        event.endDate ?? DateTime(now.year, now.month + 1, 0, 23, 59, 59);

    // Update stored filters
    _currentStartDate = startDate;
    _currentEndDate = endDate;

    // Show loading state only if not already loaded or forced
    if (state is! DashboardLoaded || event.forceReload) {
      final previous = switch (state) {
        DashboardLoaded(:final overview) => overview,
        DashboardLoading(:final previous) => previous,
        _ => null,
      };
      emit(DashboardLoading(isReloading: previous != null, previous: previous));
      log.info(
        "[DashboardBloc] Emitting DashboardLoading (isReloading: ${previous != null}).",
      );
    } else {
      log.info("[DashboardBloc] State is Loaded, refreshing data silently.");
    }

    // Use the determined (or defaulted) filters
    final params = GetFinancialOverviewParams(
      startDate: _currentStartDate,
      endDate: _currentEndDate,
    );
    log.info(
      "[DashboardBloc] Calling GetFinancialOverviewUseCase with params: Start=${params.startDate}, End=${params.endDate}",
    );

    final result = await _getFinancialOverviewUseCase(params);
    log.info(
      "[DashboardBloc] GetFinancialOverviewUseCase returned. isLeft: ${result.isLeft()}",
    );

    result.fold(
      (failure) {
        log.warning(
          "[DashboardBloc] Load failed: ${failure.message}. Emitting DashboardError.",
        );
        emit(DashboardError(failure.toDisplayMessage()));
      },
      (overview) {
        log.info("[DashboardBloc] Load successful. Emitting DashboardLoaded.");
        emit(DashboardLoaded(overview));
      },
    );

    if (_reloadAfterLoad) {
      _reloadAfterLoad = false;
      add(const LoadDashboard(forceReload: true));
    }
  }

  @override
  Future<void> close() {
    _dataChangeSubscription.cancel();
    log.info("[DashboardBloc] Canceled data change subscription and closing.");
    return super.close();
  }
}
