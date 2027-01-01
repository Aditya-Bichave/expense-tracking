import 'package:collection/collection.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/core/utils/date_formatter.dart';
import 'package:expense_tracker/features/budgets/domain/entities/budget_status.dart';
import 'package:expense_tracker/features/categories/presentation/bloc/category_management/category_management_bloc.dart';
import 'package:expense_tracker/features/categories/presentation/widgets/icon_picker_dialog.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/transactions/presentation/widgets/transaction_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_style.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

/// How much of a budget is used.
class BudgetProgressBar extends StatelessWidget {
  const BudgetProgressBar({
    super.key,
    required this.status,
    required this.uiMode,
  });

  final BudgetWithStatus status;
  final UIMode uiMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentage = status.percentageUsed.clamp(0.0, 1.0);
    final color = status.statusColor;
    final bool isQuantum = uiMode == UIMode.quantum;

    if (isQuantum) {
      return LinearPercentIndicator(
        padding: const EdgeInsets.only(),
        lineHeight: 8.0,
        percent: percentage,
        barRadius: const Radius.circular(4),
        backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.5,
        ),
        progressColor: color,
        animation: false,
      );
    } else {
      return LinearPercentIndicator(
        animation: true,
        animationDuration: 600,
        lineHeight: 20.0,
        percent: percentage,
        center: Text(
          "${(status.percentageUsed * 100).toStringAsFixed(0)}%",
          style: BridgeTextStyle(
            color: color.computeLuminance() > 0.5
                ? Colors.black87
                : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        barRadius: const Radius.circular(10),
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        progressColor: color,
      );
    }
  }
}

/// The transactions counted towards a budget.
class BudgetTransactionList extends StatelessWidget {
  const BudgetTransactionList({
    super.key,
    required this.transactions,
    required this.uiMode,
    required this.onTap,
  });

  final List<TransactionEntity> transactions;
  final UIMode uiMode;
  final void Function(TransactionEntity transaction) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modeTheme = context.modeTheme;
    final settings = context.watch<SettingsBloc>().state;
    final currency = settings.currencySymbol;
    final useTable =
        uiMode == UIMode.quantum && modeTheme?.preferDataTableForLists == true;

    if (transactions.isEmpty) {
      return Padding(
        padding: context.space.vXxl,
        child: Center(
          child: Text("No transactions found for this budget period."),
        ),
      );
    }

    if (useTable) {
      // Quantum DataTable
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: theme.dataTableTheme.headingRowHeight,
          dataRowMinHeight: theme.dataTableTheme.dataRowMinHeight,
          dataRowMaxHeight: theme.dataTableTheme.dataRowMaxHeight,
          columnSpacing: theme.dataTableTheme.columnSpacing,
          headingTextStyle: theme.dataTableTheme.headingTextStyle,
          dataTextStyle: theme.dataTableTheme.dataTextStyle,
          columns: const [
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Title')),
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Amount'), numeric: true),
          ],
          rows: transactions
              .map(
                (txn) => DataRow(
                  onSelectChanged: (selected) {
                    if (selected == true) {
                      onTap(txn);
                    }
                  },
                  cells: [
                    DataCell(Text(DateFormatter.formatDate(txn.date))),
                    DataCell(Text(txn.title, overflow: TextOverflow.ellipsis)),
                    DataCell(Text(txn.category?.name ?? 'N/A')),
                    DataCell(
                      Text(
                        CurrencyFormatter.format(txn.amount, currency),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              )
              .toList(),
        ),
      );
    } else {
      // Elemental / Aether ListView
      final bool isAether = uiMode == UIMode.aether;
      final Duration itemDelay = isAether
          ? (modeTheme?.listAnimationDelay ?? 80.ms)
          : 50.ms;
      final Duration itemDuration = isAether
          ? (modeTheme?.listAnimationDuration ?? 450.ms)
          : 300.ms;

      return ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: transactions.length,
        itemBuilder: (ctx, index) {
          final txn = transactions[index];
          Widget item = TransactionListItem(
            transaction: txn,
            currencySymbol: currency,
            onTap: () => onTap(txn),
          );
          if (isAether) {
            item = item
                .animate(delay: itemDelay * index)
                .fadeIn(duration: itemDuration)
                .slideY(begin: 0.2, curve: Curves.easeOut);
          } else {
            item = item.animate().fadeIn(
              delay: (itemDelay.inMilliseconds * 0.5 * index).ms,
            );
          }
          return Padding(
            // Add padding between items
            padding: const EdgeInsets.only(bottom: 4.0),
            child: item,
          );
        },
      );
    }
  }
}

/// The categories a budget is limited to.
class BudgetCategoryChips extends StatelessWidget {
  const BudgetCategoryChips({super.key, required this.categoryIds});

  final List<String> categoryIds;

  @override
  Widget build(BuildContext context) {
    final categoryState = context.watch<CategoryManagementBloc>().state;
    final theme = Theme.of(context);
    if (categoryState.status != CategoryManagementStatus.loaded) {
      return const SizedBox.shrink();
    }
    final allCategories = [
      ...categoryState.allExpenseCategories,
      ...categoryState.allIncomeCategories,
    ];
    final chips = categoryIds
        .map((id) {
          final category = allCategories.firstWhereOrNull((c) => c.id == id);
          if (category == null) return null;
          // Use themed icon getter (optional)
          Widget avatarIcon;
          final modeTheme = context.modeTheme;
          IconData fallbackIcon =
              availableIcons[category.iconName] ?? Icons.label;

          if (modeTheme != null) {
            String svgPath = modeTheme.assets.getCategoryIcon(
              category.iconName,
              defaultPath: '',
            );
            if (svgPath.isNotEmpty) {
              avatarIcon = SvgPicture.asset(
                svgPath,
                width: 16,
                height: 16,
                colorFilter: ColorFilter.mode(
                  category.displayColor,
                  BlendMode.srcIn,
                ),
              );
            } else {
              avatarIcon = Icon(
                fallbackIcon,
                size: 16,
                color: category.displayColor,
              );
            }
          } else {
            avatarIcon = Icon(
              fallbackIcon,
              size: 16,
              color: category.displayColor,
            );
          }

          return Chip(
            avatar: avatarIcon,
            label: Text(category.name),
            labelStyle: theme.textTheme.labelSmall?.copyWith(
              color: category.displayColor,
            ),
            backgroundColor: category.displayColor.withValues(alpha: 0.1),
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
          );
        })
        .nonNulls
        .toList();
    if (chips.isEmpty) {
      return Text(
        "Applies to: All Categories",
        style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
      );
    }
    return Wrap(
      spacing: 6.0,
      runSpacing: 4.0,
      children: [
        Text("Applies to:", style: theme.textTheme.bodySmall),
        const SizedBox(width: 4),
        ...chips,
      ],
    );
  }
}
