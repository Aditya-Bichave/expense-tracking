part of 'spending_time_report_bloc.dart';

abstract class SpendingTimeReportState extends Equatable {
  const SpendingTimeReportState();
  @override
  List<Object?> get props => [];
}

class SpendingTimeReportInitial extends SpendingTimeReportState {}

class SpendingTimeReportLoading extends SpendingTimeReportState {
  final TimeSeriesGranularity granularity;
  final bool compareToPrevious;
  const SpendingTimeReportLoading({
    required this.granularity,
    required this.compareToPrevious,
  });
  @override
  List<Object?> get props => [granularity, compareToPrevious];
}

class SpendingTimeReportLoaded extends SpendingTimeReportState {
  final SpendingTimeReportData reportData;
  final bool showComparison;
  const SpendingTimeReportLoaded(
    this.reportData, {
    required this.showComparison,
  });
  @override
  List<Object?> get props => [reportData, showComparison];
}

class SpendingTimeReportError extends SpendingTimeReportState {
  final String message;
  const SpendingTimeReportError(this.message);
  @override
  List<Object?> get props => [message];
}
