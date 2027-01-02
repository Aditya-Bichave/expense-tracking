import 'package:expense_tracker/features/accounts/presentation/bloc/account_list/account_list_bloc.dart';
import 'package:expense_tracker/core/utils/app_dialogs.dart';
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/presentation/bloc/add_edit_account/add_edit_account_bloc.dart';
import 'package:expense_tracker/features/accounts/presentation/widgets/account_form.dart';
import 'package:expense_tracker/core/utils/enums.dart'; // Shared FormStatus
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class AddEditAccountPage extends StatelessWidget {
  final String? accountId;
  final AssetAccount? account; // Received via route 'extra'

  const AddEditAccountPage({super.key, this.accountId, this.account});

  Future<void> _delete(BuildContext context, AssetAccount account) async {
    final confirmed = await AppDialogs.showConfirmation(
      context,
      title: 'Delete account?',
      content:
          '"${account.name}" will be removed. An account that still has '
          'transactions cannot be deleted.',
      confirmText: 'Delete',
      confirmColor: context.kit.colors.error,
    );
    if (confirmed != true || !context.mounted) return;
    final accounts = context.read<AccountListBloc>();
    // The list reloads after a deletion and reports an error otherwise.
    final outcome = accounts.stream.firstWhere(
      (s) => s is AccountListError || s is AccountListLoading,
    );
    accounts.add(DeleteAccountRequested(account.id));
    final result = await outcome;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result is AccountListError
                ? plainMessage(result.message)
                : 'Account deleted',
          ),
        ),
      );
    if (result is! AccountListError) context.goNamed(RouteNames.accounts);
  }

  @override
  Widget build(BuildContext context) {
    final bool isEditing = account != null;
    log.info(
      "[AddEditAccountPage] Build called. Editing: $isEditing, AccountId: $accountId, InitialCurrentBalance: ${account?.currentBalance}",
    );

    return BlocProvider(
      create: (context) => sl<AddEditAccountBloc>(param1: account),
      child: BlocListener<AddEditAccountBloc, AddEditAccountState>(
        listener: (context, state) {
          log.info(
            "[AddEditAccountPage] BlocListener received state: Status=${state.status}",
          );
          if (state.status == FormStatus.success) {
            log.info(
              "[AddEditAccountPage] Form submission successful. Popping route.",
            );
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    'Account ${isEditing ? 'updated' : 'added'} successfully!',
                  ),
                  backgroundColor: context.kit.colors.success,
                ),
              );
            if (context.canPop()) {
              context.pop();
            } else {
              log.warning(
                "[AddEditAccountPage] Cannot pop context after successful save.",
              );
              context.goNamed(RouteNames.accounts); // Navigate to accounts tab
            }
          } else if (state.status == FormStatus.error &&
              state.errorMessage != null) {
            log.warning(
              "[AddEditAccountPage] Form submission error: ${state.errorMessage}",
            );
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text('Error: ${plainMessage(state.errorMessage)}'),
                  backgroundColor: context.kit.colors.error,
                ),
              );
            context.read<AddEditAccountBloc>().add(
              const ClearAccountFormMessage(),
            );
          }
        },
        child: BridgeScaffold(
          appBar: AppBar(
            title: Text(isEditing ? 'Edit Account' : 'Add Account'),
            actions: [
              if (account case final account?)
                Builder(
                  builder: (context) => IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete Account',
                    onPressed:
                        context.watch<AccountListBloc>().state
                            is AccountListLoaded
                        ? () => _delete(context, account)
                        : null,
                  ),
                ),
            ],
          ),
          body: BlocBuilder<AddEditAccountBloc, AddEditAccountState>(
            builder: (context, state) {
              log.info(
                "[AddEditAccountPage] BlocBuilder building for status: ${state.status}",
              );

              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: state.status == FormStatus.submitting
                    ? const Center(
                        key: ValueKey('loading'),
                        child: BridgeCircularProgressIndicator(),
                      )
                    : AccountForm(
                        key: const ValueKey('form'),
                        initialAccount:
                            state.initialAccount, // Use state's account
                        currentBalanceForDisplay:
                            state.initialAccount?.currentBalance,
                        onSubmit: (name, type, initialBalanceFromForm) {
                          log.info(
                            "[AddEditAccountPage] Form submitted. Dispatching SaveAccountRequested. Balance value from form: $initialBalanceFromForm",
                          );
                          context.read<AddEditAccountBloc>().add(
                            SaveAccountRequested(
                              name: name,
                              type: type,
                              // Pass the value from the form field as the 'initialBalance'
                              initialBalance: initialBalanceFromForm,
                              existingAccountId:
                                  accountId, // Use accountId from route param
                            ),
                          );
                        },
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}
