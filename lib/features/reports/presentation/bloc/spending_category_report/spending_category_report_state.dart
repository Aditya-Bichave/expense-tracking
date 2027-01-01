part of 'spending_category_report_bloc.dart';

abstract class SpendingCategoryReportState extends Equatable {
  const SpendingCategoryReportState();
  @override
  List<Object?> get props => [];
}

class SpendingCategoryReportInitial extends SpendingCategoryReportState {}

class SpendingCategoryReportLoading extends SpendingCategoryReportState {
  final bool compareToPrevious;
  const SpendingCategoryReportLoading({required this.compareToPrevious});
  @override
  List<Object?> get props => [compareToPrevious];
}

class SpendingCategoryReportLoaded extends SpendingCategoryReportState {
  final SpendingCategoryReportData reportData;
  final bool showComparison;
  const SpendingCategoryReportLoaded(
    this.reportData, {
    required this.showComparison,
  });
  @override
  List<Object?> get props => [reportData, showComparison];
}

class SpendingCategoryReportError extends SpendingCategoryReportState {
  final String message;
  const SpendingCategoryReportError(this.message);
  @override
  List<Object?> get props => [message];
}
