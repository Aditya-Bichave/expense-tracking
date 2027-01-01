part of 'spending_time_report_bloc.dart';

abstract class SpendingTimeReportEvent extends Equatable {
  const SpendingTimeReportEvent();
  @override
  List<Object?> get props => [];
}

class LoadSpendingTimeReport extends SpendingTimeReportEvent {
  final TimeSeriesGranularity? granularity;
  final bool compareToPrevious;
  const LoadSpendingTimeReport({
    this.granularity,
    this.compareToPrevious = false,
  });
  @override
  List<Object?> get props => [granularity, compareToPrevious];
}

class ChangeGranularity extends SpendingTimeReportEvent {
  final TimeSeriesGranularity granularity;
  const ChangeGranularity(this.granularity);
  @override
  List<Object?> get props => [granularity];
}

class ToggleTimeComparison extends SpendingTimeReportEvent {
  const ToggleTimeComparison();
}

// Internal event for filter changes
class _FilterChanged extends SpendingTimeReportEvent {
  const _FilterChanged();
}
