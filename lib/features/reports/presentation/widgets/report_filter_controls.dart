import 'package:expense_tracker/core/utils/date_formatter.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/reports/presentation/bloc/report_filter/report_filter_bloc.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart'; // Added
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:multi_select_flutter/multi_select_flutter.dart';
import 'package:expense_tracker/ui_bridge/bridge_elevated_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_list_tile.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_style.dart';
import 'package:expense_tracker/ui_bridge/bridge_decoration.dart';
import 'package:expense_tracker/ui_bridge/bridge_border_radius.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class ReportFilterControls extends StatelessWidget {
  const ReportFilterControls({super.key});

  static Future<void> showFilterSheet(BuildContext context) async {
    final filterBloc = BlocProvider.of<ReportFilterBloc>(context);
    if (filterBloc.state.optionsStatus != FilterOptionsStatus.loaded) {
      filterBloc.add(const LoadFilterOptions(forceReload: true));
      // Consider showing a loading indicator briefly or disabling button until loaded
      try {
        await filterBloc.stream
            .firstWhere(
              (state) =>
                  state.optionsStatus == FilterOptionsStatus.loaded ||
                  state.optionsStatus == FilterOptionsStatus.error,
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
      if (!context.mounted) return;
      if (filterBloc.state.optionsStatus != FilterOptionsStatus.loaded) {
        AppToast.show(
          context,
          'The filters could not be loaded. Try again.',
          type: AppToastType.error,
        );
        return;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BridgeBorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        // Provide the SAME Filter Bloc instance down to the sheet content
        return BlocProvider.value(
          value: filterBloc,
          child: const ReportFilterSheetContent(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}

class ReportFilterSheetContent extends StatefulWidget {
  const ReportFilterSheetContent({super.key});
  @override
  State<ReportFilterSheetContent> createState() =>
      _ReportFilterSheetContentState();
}

class _ReportFilterSheetContentState extends State<ReportFilterSheetContent> {
  late DateTime _tempStartDate;
  late DateTime _tempEndDate;
  late List<String> _tempSelectedCategoryIds;
  late List<String> _tempSelectedAccountIds;
  late List<String> _tempSelectedBudgetIds;
  late List<String> _tempSelectedGoalIds;
  late TransactionType?
  _tempSelectedTransactionType; // Corrected state variable

  @override
  void initState() {
    super.initState();
    // Initialize local state from BLoC state WHEN the sheet is built
    final currentState = context.read<ReportFilterBloc>().state;
    _tempStartDate = currentState.startDate;
    _tempEndDate = currentState.endDate;
    _tempSelectedCategoryIds = List.from(currentState.selectedCategoryIds);
    _tempSelectedAccountIds = List.from(currentState.selectedAccountIds);
    _tempSelectedBudgetIds = List.from(currentState.selectedBudgetIds);
    _tempSelectedGoalIds = List.from(currentState.selectedGoalIds);
    _tempSelectedTransactionType = currentState.selectedTransactionType;
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final initialRange = DateTimeRange(
      start: _tempStartDate,
      end: _tempEndDate,
    );
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      initialDateRange: initialRange,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null && mounted) {
      setState(() {
        _tempStartDate = picked.start;
        _tempEndDate = picked.end;
      });
    }
  }

  void _applyFilters() {
    context.read<ReportFilterBloc>().add(
      UpdateReportFilters(
        startDate: _tempStartDate,
        endDate: _tempEndDate,
        categoryIds: _tempSelectedCategoryIds,
        accountIds: _tempSelectedAccountIds,
        budgetIds: _tempSelectedBudgetIds,
        goalIds: _tempSelectedGoalIds,
        transactionType: _tempSelectedTransactionType, // Pass the value
      ),
    );
    Navigator.pop(context);
  }

  void _clearFilters() {
    context.read<ReportFilterBloc>().add(const ClearReportFilters());
    Navigator.pop(context);
  }

  /// Lets people pick some of [items]; picking none means all of them.
  Widget _choice(
    String what,
    IconData icon,
    List<MultiSelectItem<String>> items,
    List<String> selected,
    ValueChanged<List<String>> onSelected,
  ) => MultiSelectDialogField<String>(
    items: items,
    initialValue: selected,
    title: Text('Choose ${what.toLowerCase()}'),
    buttonText: Text(
      selected.isEmpty ? 'All $what' : '$what: ${selected.length} selected',
      overflow: TextOverflow.ellipsis,
    ),
    buttonIcon: Icon(icon),
    decoration: BridgeDecoration(
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: context.kit.radii.small,
    ),
    chipDisplay: MultiSelectChipDisplay.none(),
    onConfirm: (ids) => setState(() => onSelected(ids)),
    searchable: true,
    searchHint: 'Search ${what.toLowerCase()}',
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocBuilder<ReportFilterBloc, ReportFilterState>(
      builder: (context, state) {
        // Prepare items based on LATEST state
        final categoryItems = [
          for (var c in state.availableCategories)
            if (c.id != Category.uncategorized.id)
              MultiSelectItem<String>(c.id, c.name),
        ];
        final accountItems = state.availableAccounts
            .map((a) => MultiSelectItem<String>(a.id, a.name))
            .toList();
        final budgetItems = state.availableBudgets
            .map((b) => MultiSelectItem<String>(b.id, b.name))
            .toList();
        final goalItems = state.availableGoals
            .map((g) => MultiSelectItem<String>(g.id, g.name))
            .toList();

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            top: 16,
            left: 16,
            right: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filter Report Data',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                if (state.optionsStatus == FilterOptionsStatus.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(),
                  ),
                const SizedBox(height: 16),
                AbsorbPointer(
                  absorbing: state.optionsStatus == FilterOptionsStatus.loading,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Date Range
                      BridgeListTile(
                        leading: const Icon(Icons.date_range_outlined),
                        title: const Text('Date Range'),
                        subtitle: Text(
                          '${DateFormatter.formatDate(_tempStartDate)} - ${DateFormatter.formatDate(_tempEndDate)}',
                        ),
                        trailing: const Icon(Icons.edit_calendar_outlined),
                        onTap: () => _selectDateRange(context),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: theme.dividerColor),
                          borderRadius: context.kit.radii.small,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Transaction Type Filter
                      DropdownButtonFormField<TransactionType?>(
                        initialValue:
                            _tempSelectedTransactionType, // Use local temp state
                        decoration: InputDecoration(
                          labelText: 'Transaction Type',
                          prefixIcon: Icon(
                            _tempSelectedTransactionType ==
                                    TransactionType.expense
                                ? Icons.arrow_downward
                                : _tempSelectedTransactionType ==
                                      TransactionType.income
                                ? Icons.arrow_upward
                                : Icons.swap_vert,
                            size: 20,
                          ),
                          border: const OutlineInputBorder(),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                        ),
                        hint: const Text('All Types'),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem<TransactionType?>(
                            value: null,
                            child: Text('All Types'),
                          ),
                          DropdownMenuItem<TransactionType?>(
                            value: TransactionType.expense,
                            child: Text('Expenses Only'),
                          ),
                          DropdownMenuItem<TransactionType?>(
                            value: TransactionType.income,
                            child: Text('Income Only'),
                          ),
                        ],
                        onChanged: (TransactionType? newValue) => setState(
                          () => _tempSelectedTransactionType = newValue,
                        ), // Update local temp state
                      ),
                      const SizedBox(height: 16),

                      _choice(
                        'Accounts',
                        Icons.account_balance_wallet_outlined,
                        accountItems,
                        _tempSelectedAccountIds,
                        (ids) => _tempSelectedAccountIds = ids,
                      ),
                      const SizedBox(height: 16),
                      _choice(
                        'Categories',
                        Icons.category_outlined,
                        categoryItems,
                        _tempSelectedCategoryIds,
                        (ids) => _tempSelectedCategoryIds = ids,
                      ),
                      const SizedBox(height: 16),
                      _choice(
                        'Budgets',
                        Icons.pie_chart_outline,
                        budgetItems,
                        _tempSelectedBudgetIds,
                        (ids) => _tempSelectedBudgetIds = ids,
                      ),
                      const SizedBox(height: 16),
                      _choice(
                        'Goals',
                        Icons.savings_outlined,
                        goalItems,
                        _tempSelectedGoalIds,
                        (ids) => _tempSelectedGoalIds = ids,
                      ),
                      const SizedBox(height: 24),

                      // Action Buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          BridgeTextButton(
                            onPressed: _clearFilters,
                            child: const Text('Clear All'),
                          ),
                          Row(
                            children: [
                              BridgeTextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(width: 8),
                              BridgeElevatedButton(
                                onPressed:
                                    state.optionsStatus ==
                                        FilterOptionsStatus.loaded
                                    ? _applyFilters
                                    : null,
                                child: Text(
                                  state.optionsStatus ==
                                          FilterOptionsStatus.loaded
                                      ? 'Apply Filters'
                                      : 'Loading options...',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
