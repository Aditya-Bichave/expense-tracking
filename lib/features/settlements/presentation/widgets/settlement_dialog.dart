import 'package:expense_tracker/core/constants/app_constants.dart';
import 'package:expense_tracker/core/services/upi_service.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/features/groups/domain/entities/simplified_debt.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_bloc.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_event.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_state.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_dialog.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Pays a debt and records it. Closes with `true` once the payment is saved.
class SettlementDialog extends StatelessWidget {
  const SettlementDialog({
    super.key,
    required this.groupId,
    required this.debt,
    required this.currency,
  });

  final String groupId;
  final SimplifiedDebt debt;
  final String currency;

  void _record(BuildContext context) =>
      context.read<RecordSettlementBloc>().add(
        SubmitSettlement(
          groupId: groupId,
          receiverId: debt.toUserId,
          currency: currency,
        ),
      );

  Future<void> _payWithUpi(BuildContext context, String upiId) async {
    await UpiService.launchUpiPayment(
      context: context,
      upiId: upiId,
      payeeName: debt.toUserName,
      amount: debt.amount,
      transactionNote: 'Settlement via ${AppConstants.appName}',
    );
    if (!context.mounted) return;
    // The payment app does not report back, so only the person knows.
    final paid = await AppDialog.show<bool>(
      context: context,
      title: 'Did the payment go through?',
      confirmLabel: 'Yes, record it',
      onConfirm: () => Navigator.of(context, rootNavigator: true).pop(true),
      cancelLabel: 'Not yet',
    );
    if (paid == true && context.mounted) _record(context);
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    // UPI only moves rupees. For another currency it would take the same number
    // of the wrong money.
    final upiId = currency == 'INR' ? debt.toUserUpi?.trim() : null;

    return BlocConsumer<RecordSettlementBloc, RecordSettlementState>(
      listenWhen: (before, now) => before.status != now.status,
      listener: (context, state) {
        if (state.status == FormStatus.success) Navigator.pop(context, true);
      },
      builder: (context, state) {
        final busy = state.status == FormStatus.processing;
        return AppDialog(
          title: 'Settle with ${debt.toUserName}',
          contentWidget: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  CurrencyFormatter.format(debt.amount, currency),
                  style: kit.typography.display,
                ),
              ),
              kit.spacing.gapLg,
              if (upiId != null && upiId.isNotEmpty) ...[
                AppButton(
                  onPressed: busy ? null : () => _payWithUpi(context, upiId),
                  icon: const Icon(Icons.payment),
                  label: 'Pay with UPI',
                ),
                kit.spacing.gapSm,
                Text(
                  upiId,
                  style: kit.typography.caption.copyWith(
                    color: kit.colors.textSecondary,
                  ),
                ),
                kit.spacing.gapLg,
              ],
              Text(
                plainMessage(
                  state.errorMessage,
                  'Paid in cash or another way?',
                ),
                style: kit.typography.body.copyWith(
                  color: state.errorMessage == null ? null : kit.colors.error,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          confirmLabel: busy ? 'Saving…' : 'Mark as paid',
          onConfirm: busy ? null : () => _record(context),
          cancelLabel: 'Cancel',
        );
      },
    );
  }
}
