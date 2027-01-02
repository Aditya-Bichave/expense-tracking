import 'package:equatable/equatable.dart';

class SubmitSettlement extends Equatable {
  final String groupId;
  final String receiverId;
  final String currency;

  const SubmitSettlement({
    required this.groupId,
    required this.receiverId,
    required this.currency,
  });

  @override
  List<Object?> get props => [groupId, receiverId, currency];
}
