import 'package:equatable/equatable.dart';
import 'simplified_debt.dart';

class GroupBalances extends Equatable {
  final double myNetBalance;
  final List<SimplifiedDebt> simplifiedDebts;

  /// User id to name, for everyone in the group.
  final Map<String, String> memberNames;

  const GroupBalances({
    required this.myNetBalance,
    required this.simplifiedDebts,
    this.memberNames = const {},
  });

  factory GroupBalances.fromJson(Map<String, dynamic> json) {
    return GroupBalances(
      myNetBalance: (json['my_net_balance'] as num).toDouble(),
      simplifiedDebts:
          (json['simplified_debts'] as List<dynamic>?)
              ?.map((e) => SimplifiedDebt.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      memberNames: {
        for (final member in json['members'] as List<dynamic>? ?? const [])
          member['user_id'] as String: member['user_name'] as String,
      },
    );
  }

  @override
  List<Object?> get props => [myNetBalance, simplifiedDebts, memberNames];
}
