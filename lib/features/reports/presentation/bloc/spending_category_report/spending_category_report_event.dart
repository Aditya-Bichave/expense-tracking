part of 'spending_category_report_bloc.dart';

abstract class SpendingCategoryReportEvent extends Equatable {
  const SpendingCategoryReportEvent();
  @override
  List<Object?> get props => [];
}

class LoadSpendingCategoryReport extends SpendingCategoryReportEvent {
  final bool compareToPrevious;
  const LoadSpendingCategoryReport({this.compareToPrevious = false});
  @override
  List<Object?> get props => [compareToPrevious];
}

class ToggleSpendingComparison extends SpendingCategoryReportEvent {
  const ToggleSpendingComparison();
}

// Internal event triggered by filter changes
class _FilterChanged extends SpendingCategoryReportEvent {
  const _FilterChanged();
}
