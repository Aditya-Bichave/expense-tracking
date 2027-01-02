import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_card.dart';

class GroupBalanceCard extends StatelessWidget {
  final double netBalance;

  /// The group's currency, which may differ from the user's own.
  final String currency;

  const GroupBalanceCard({
    super.key,
    required this.netBalance,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    // Adding up shares leaves tiny remainders, so compare in whole cents.
    final isSettled = (netBalance * 100).round() == 0;
    final isOwed = netBalance > 0;
    final amount = CurrencyFormatter.format(netBalance.abs(), currency);

    String text;
    Color color;

    if (isSettled) {
      text = 'You are settled up';
      color = kit.colors.textSecondary;
    } else if (isOwed) {
      text = 'You are owed $amount';
      color = kit.colors.success;
    } else {
      text = 'You owe $amount';
      color = kit.colors.danger;
    }

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Your Balance",
                  style: kit.typography.labelLarge.copyWith(
                    color: kit.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  text,
                  style: kit.typography.title.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Icon(
              isSettled
                  ? Icons.check_circle_outline
                  : (isOwed ? Icons.arrow_upward : Icons.arrow_downward),
              color: color,
              size: 32,
            ),
          ],
        ),
      ),
    );
  }
}
