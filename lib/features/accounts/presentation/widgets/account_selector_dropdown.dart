import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/presentation/bloc/account_list/account_list_bloc.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_style.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class AccountSelectorDropdown extends StatelessWidget {
  final String? selectedAccountId;
  final ValueChanged<String?> onChanged;
  final String? Function(String?)? validator;
  final String labelText;
  final String hintText;
  final bool isRequired;

  const AccountSelectorDropdown({
    super.key,
    required this.onChanged,
    this.selectedAccountId,
    this.validator,
    this.labelText = 'Account',
    this.hintText = 'Select Account',
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<AccountListBloc, AccountListState>(
      builder: (context, state) {
        log.info(
          "[AccountSelector] BlocBuilder running for state: ${state.runtimeType}",
        );
        List<AssetAccount> accounts = [];
        bool isLoading = false;
        String? errorMessage;

        if (state is AccountListLoading) {
          isLoading = true;
          final previousState = context.read<AccountListBloc>().state;
          if (previousState is AccountListLoaded) {
            accounts = previousState.accounts;
          }
        } else if (state is AccountListLoaded) {
          accounts = state.accounts;
        } else if (state is AccountListError) {
          log.severe(
            "[AccountSelector] Error state detected: ${state.message}",
          );
          errorMessage =
              "Error loading accounts: ${plainMessage(state.message)}";
        } else if (state is AccountListInitial) {
          isLoading = true;
        }

        // Safeguard: Ensure the selected value exists in the list.
        String? displayValue = selectedAccountId;
        if (selectedAccountId != null &&
            !accounts.any((acc) => acc.id == selectedAccountId)) {
          log.warning(
            "[AccountSelector] Selected ID '$selectedAccountId' is not in the current list of accounts. Displaying as null.",
          );
          displayValue = null;
        }

        // Construct label with asterisk if required
        final Widget? labelWidget = isRequired
            ? Text.rich(
                TextSpan(
                  text: labelText,
                  children: [
                    TextSpan(
                      text: ' *',
                      style: BridgeTextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                ),
              )
            : null;

        return DropdownButtonFormField<String>(
          initialValue: displayValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: isRequired ? null : labelText,
            label: labelWidget,
            hintText: isLoading && accounts.isEmpty ? 'Loading...' : hintText,
            border: const OutlineInputBorder(),
            errorText: errorMessage,
            prefixIcon: Icon(Icons.account_balance_wallet_outlined),
            suffixIcon: isLoading && accounts.isEmpty
                ? Padding(
                    padding: context.space.allMd,
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: BridgeCircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          onChanged: (isLoading || errorMessage != null)
              ? null
              : (String? newValue) {
                  log.info(
                    "[AccountSelector] Dropdown changed. New value: $newValue",
                  );
                  onChanged(newValue);
                },
          items: (isLoading || errorMessage != null)
              ? []
              : accounts.map((AssetAccount account) {
                  return DropdownMenuItem<String>(
                    value: account.id,
                    child: Row(
                      children: [
                        Icon(
                          account.iconData,
                          size: 20,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            account.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
          validator:
              validator ??
              (value) {
                if (value == null || value.isEmpty) {
                  return 'Please select an account';
                }
                return null;
              },
          hint: accounts.isEmpty && !isLoading && errorMessage == null
              ? const Text('No accounts available')
              : Text(hintText),
        );
      },
    );
  }
}
