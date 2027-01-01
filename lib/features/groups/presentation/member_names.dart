import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/group_balances_bloc.dart';
import 'package:expense_tracker/features/groups/presentation/bloc/group_balances/group_balances_state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

extension MemberNames on BuildContext {
  /// "You", the member's name, or "Member" until the names have arrived. Call
  /// it while building, below a [GroupBalancesBloc].
  String memberName(String userId) {
    final auth = read<AuthBloc>().state;
    if (auth is AuthAuthenticated && auth.user.id == userId) return 'You';
    final balances = watch<GroupBalancesBloc>().state;
    final name = balances is GroupBalancesLoaded
        ? balances.balances.memberNames[userId]?.trim()
        : null;
    return name == null || name.isEmpty ? 'Member' : name;
  }
}
