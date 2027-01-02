import 'package:equatable/equatable.dart';

enum FormStatus { initial, processing, success, failure }

class RecordSettlementState extends Equatable {
  final FormStatus status;
  final String? errorMessage;

  const RecordSettlementState([
    this.status = FormStatus.initial,
    this.errorMessage,
  ]);

  @override
  List<Object?> get props => [status, errorMessage];
}
