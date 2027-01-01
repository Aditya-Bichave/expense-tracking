import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:intl/intl.dart';
import 'package:expense_tracker/ui_bridge/bridge_card.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class RecurringRuleListItem extends StatelessWidget {
  final RecurringRule rule;
  final VoidCallback onTap;

  const RecurringRuleListItem({
    super.key,
    required this.rule,
    required this.onTap,
    this.onPauseResume,
  });

  final VoidCallback? onPauseResume;

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsBloc>().state.currencySymbol;
    final theme = Theme.of(context);
    return BridgeCard(
      margin: EdgeInsets.symmetric(
        horizontal: context.space.lg,
        vertical: context.space.xs,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: context.space.allLg,
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.secondaryContainer,
                child: Icon(
                  Icons.autorenew,
                  color: context.kit.colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.description,
                      style: theme.textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${switch (rule.status) {
                        RuleStatus.paused => 'Paused',
                        RuleStatus.completed => 'Ended',
                        RuleStatus.active => 'Next: ${DateFormat.yMd().format(rule.nextOccurrenceDate)}',
                      }} • Repeats ${rule.frequency.name}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${rule.transactionType == TransactionType.expense ? '-' : '+'} ${CurrencyFormatter.format(rule.amount, currency)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: rule.transactionType == TransactionType.expense
                          ? context.kit.colors.danger
                          : context.kit.colors.success,
                    ),
                  ),
                  if (rule.status != RuleStatus.completed)
                    IconButton(
                      tooltip: rule.status == RuleStatus.paused
                          ? 'Resume'
                          : 'Pause',
                      onPressed: onPauseResume,
                      icon: Icon(
                        rule.status == RuleStatus.paused
                            ? Icons.play_circle_outline
                            : Icons.pause_circle_outline,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
