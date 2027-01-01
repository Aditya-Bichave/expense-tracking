part of 'income_expense_report_bloc.dart';

abstract class IncomeExpenseReportState extends Equatable {
  const IncomeExpenseReportState();
  @override
  List<Object?> get props => [];
}

class IncomeExpenseReportInitial extends IncomeExpenseReportState {}

class IncomeExpenseReportLoading extends IncomeExpenseReportState {
  final IncomeExpensePeriodType periodType;
  final bool compareToPrevious;
  const IncomeExpenseReportLoading({
    required this.periodType,
    required this.compareToPrevious,
  });
  @override
  List<Object?> get props => [periodType, compareToPrevious];
}

class IncomeExpenseReportLoaded extends IncomeExpenseReportState {
  final IncomeExpenseReportData reportData;
  final bool showComparison;
  const IncomeExpenseReportLoaded(
    this.reportData, {
    required this.showComparison,
  });
  @override
  List<Object?> get props => [reportData, showComparison];
}

class IncomeExpenseReportError extends IncomeExpenseReportState {
  final String message;
  const IncomeExpenseReportError(this.message);
  @override
  List<Object?> get props => [message];
}
