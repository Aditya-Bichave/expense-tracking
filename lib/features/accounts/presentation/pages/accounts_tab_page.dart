// ignore_for_file: deprecated_member_use

import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/core/widgets/section_header.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/presentation/bloc/account_list/account_list_bloc.dart';
import 'package:expense_tracker/features/accounts/presentation/widgets/account_card.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_style.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class AccountsTabPage extends StatelessWidget {
  const AccountsTabPage({super.key});

  void _navigateToAccountDetail(BuildContext context, AssetAccount account) {
    log.info(
      "[AccountsTabPage] Navigating to Edit Account for ID: ${account.id}",
    );
    context.pushNamed(
      RouteNames.editAccount,
      pathParameters: {RouteNames.paramAccountId: account.id},
      extra: account,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modeTheme = context.modeTheme;

    return BridgeScaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          final bloc = context.read<AccountListBloc>();
          bloc.add(const LoadAccounts(forceReload: true));
          try {
            await bloc.stream
                .firstWhere(
                  (state) => state is! AccountListLoading || !state.isReloading,
                )
                .timeout(const Duration(seconds: 5));
          } catch (_) {}
        },
        child: ListView(
          padding:
              modeTheme?.pagePadding.copyWith(
                top: 8,
                bottom: context.endOfListPadding,
              ) ??
              EdgeInsets.only(top: 8.0, bottom: context.endOfListPadding),
          children: [_buildAssetContent(context, theme, modeTheme)],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add_account_fab_sub',
        tooltip: 'Add Asset Account',
        onPressed: () => context.pushNamed(RouteNames.addAccount),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildAssetContent(
    BuildContext context,
    ThemeData theme,
    AppModeTheme? modeTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Assets'),
        BlocBuilder<AccountListBloc, AccountListState>(
          builder: (context, state) {
            if (state is AccountListLoading && !state.isReloading) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: BridgeCircularProgressIndicator(),
                ),
              );
            }
            if (state is AccountListError) {
              return Padding(
                padding: context.space.allLg,
                child: Center(
                  child: Text(
                    'Error loading accounts: ${plainMessage(state.message)}',
                    style: BridgeTextStyle(color: theme.colorScheme.error),
                  ),
                ),
              );
            }
            if (state is AccountListLoaded ||
                (state is AccountListLoading && state.isReloading)) {
              final accounts = (state is AccountListLoaded)
                  ? state.items
                  : (context.read<AccountListBloc>().state is AccountListLoaded)
                  ? (context.read<AccountListBloc>().state as AccountListLoaded)
                        .items
                  : <AssetAccount>[];
              final double totalAssets = accounts.fold(
                0.0,
                (sum, acc) => sum + acc.currentBalance,
              );
              final settingsState = context.watch<SettingsBloc>().state;
              final currencySymbol = settingsState.currencySymbol;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 4.0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Assets:',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          CurrencyFormatter.format(totalAssets, currencySymbol),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (accounts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 24.0,
                      ),
                      child: Center(
                        child: Text(
                          'No asset accounts added yet.\nTap the "+" button below to add one.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: accounts.length,
                      itemBuilder: (ctx, index) {
                        final account = accounts[index];
                        return AccountCard(
                          account: account,
                          onTap: () =>
                              _navigateToAccountDetail(context, account),
                        );
                      },
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 12.0,
                    ),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add_circle_outline),
                      label: Text('Add Asset Account'),
                      onPressed: () => context.pushNamed(RouteNames.addAccount),
                      style: OutlinedButton.styleFrom(
                        padding: context.space.vMd,
                        textStyle: theme.textTheme.labelLarge,
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                        minimumSize: const Size.fromHeight(
                          45,
                        ), // Make button full width like liability one
                      ),
                    ),
                  ),
                ],
              );
            }
            // Fallback for Initial state
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: BridgeCircularProgressIndicator(),
              ),
            );
          },
        ),
      ],
    );
  }
}
