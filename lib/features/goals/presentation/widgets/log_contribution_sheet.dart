import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/utils/date_formatter.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal_contribution.dart';
import 'package:expense_tracker/features/goals/presentation/bloc/log_contribution/log_contribution_bloc.dart';

import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/l10n/app_localizations.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:expense_tracker/ui_bridge/bridge_list_tile.dart';

class LogContributionSheet extends StatefulWidget {
  final GoalContribution? initialContribution;

  const LogContributionSheet({super.key, this.initialContribution});

  @override
  State<LogContributionSheet> createState() => _LogContributionSheetState();
}

class _LogContributionSheetState extends State<LogContributionSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _amountController;
  late TextEditingController _noteController;
  late DateTime _selectedDate;
  late bool _isEditing;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialContribution;
    _isEditing = initial != null;
    _amountController = TextEditingController(
      text: initial?.amount.toStringAsFixed(2) ?? '',
    );
    _noteController = TextEditingController(text: initial?.note ?? '');
    _selectedDate = initial?.date ?? DateTime.now();
    log.info("[LogContribSheet] initState. Editing: $_isEditing");
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime initial = _selectedDate;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null && mounted) {
      setState(
        () => _selectedDate = DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  void _submitForm() {
    if (_formKey.currentState!.validate()) {
      log.info(
        "[LogContribSheet] Form validated, dispatching SaveContribution.",
      );
      context.read<LogContributionBloc>().add(
        SaveContribution(
          amount:
              double.tryParse(_amountController.text.replaceAll(',', '.')) ??
              0.0,
          date: _selectedDate,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        ),
      );
    } else {
      log.warning("[LogContribSheet] Form validation failed.");
    }
  }

  Widget? _getPrefixIcon(
    BuildContext context,
    String iconKey,
    IconData fallbackIcon,
  ) {
    final modeTheme = context.modeTheme;
    final theme = Theme.of(context);
    if (modeTheme != null) {
      String svgPath = modeTheme.assets.getCommonIcon(iconKey, defaultPath: '');
      if (svgPath.isNotEmpty) {
        return Padding(
          padding: context.space.allMd,
          child: SvgPicture.asset(
            svgPath,
            width: 20,
            height: 20,
            colorFilter: ColorFilter.mode(
              theme.colorScheme.onSurfaceVariant,
              BlendMode.srcIn,
            ),
          ),
        );
      }
    }
    return Icon(fallbackIcon);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modeTheme = context.modeTheme;
    final settingsState = context.watch<SettingsBloc>().state;
    final currencySymbol = settingsState.currencySymbol;

    return BlocListener<LogContributionBloc, LogContributionState>(
      listener: (context, state) {
        if (state.status == LogContributionStatus.success) {
          log.info("[LogContribSheet] Save successful. Popping sheet.");
          Navigator.of(context).pop(true);
        } else if (state.status == LogContributionStatus.error &&
            state.errorMessage != null) {
          log.warning("[LogContribSheet] Save error: ${state.errorMessage}");
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Error: ${plainMessage(state.errorMessage)}'),
                backgroundColor: theme.colorScheme.error,
              ),
            );
          context.read<LogContributionBloc>().add(
            const ClearContributionMessage(),
          );
        }
      },
      child: Padding(
        padding:
            modeTheme?.pagePadding.copyWith(
              left: 20,
              right: 20,
              top: 8,
              bottom: 20,
            ) ??
            context.space.allXl,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit Contribution' : 'Log Contribution',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              AppTextField(
                controller: _amountController,
                label: 'Amount Contributed',
                prefixText: '$currencySymbol ',
                prefixIcon: _getPrefixIcon(
                  context,
                  'savings',
                  Icons.savings_outlined,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d*[,.]?\d{0,2}'),
                  ),
                ],
                validator: (value) =>
                    (double.tryParse((value ?? '').replaceAll(',', '.')) ?? 0) >
                        0
                    ? null
                    : 'Enter an amount',
              ),
              SizedBox(height: 16),

              BridgeListTile(
                contentPadding: context.space.hXxs,
                shape:
                    theme.inputDecorationTheme.enabledBorder ??
                    const OutlineInputBorder(),
                leading: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12.0),
                  child: _getPrefixIcon(
                    context,
                    'calendar',
                    Icons.calendar_today,
                  ),
                ),
                title: Text(AppLocalizations.of(context)!.contributionDate),
                subtitle: Text(DateFormatter.formatDate(_selectedDate)),
                trailing: const Padding(
                  padding: EdgeInsetsDirectional.only(end: 8.0),
                  child: Icon(Icons.edit_calendar_outlined),
                ),
                onTap: () => _selectDate(context),
              ),
              const SizedBox(height: 16),

              AppTextField(
                controller: _noteController,
                label: 'Note (Optional)',
                prefixIcon: _getPrefixIcon(
                  context,
                  'notes',
                  Icons.note_alt_outlined,
                ),
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  if (_isEditing)
                    AppButton(
                      variant: AppButtonVariant.destructiveSecondary,
                      icon: const Icon(Icons.delete_outline),
                      label: "Delete",
                      onPressed:
                          context.watch<LogContributionBloc>().state.status ==
                              LogContributionStatus.loading
                          ? null
                          : () async {
                              context.read<LogContributionBloc>().add(
                                const DeleteContribution(),
                              );
                            },
                    ),
                  if (_isEditing) const SizedBox(width: 10),
                  Expanded(
                    child:
                        BlocBuilder<LogContributionBloc, LogContributionState>(
                          builder: (context, state) {
                            final isLoading =
                                state.status == LogContributionStatus.loading;
                            return AppButton(
                              key: const ValueKey('button_submit_contribution'),
                              variant: AppButtonVariant.primary,
                              isLoading: isLoading,
                              icon: isLoading
                                  ? null
                                  : Icon(
                                      _isEditing
                                          ? Icons.save_outlined
                                          : Icons.add_task_outlined,
                                    ),
                              label: _isEditing ? 'Update' : 'Add',
                              onPressed: isLoading ? null : _submitForm,
                            );
                          },
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> showLogContributionSheet(
  BuildContext context,
  String goalId, {
  GoalContribution? initialContribution,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) => BlocProvider(
      create: (_) => sl<LogContributionBloc>()
        ..add(
          InitializeContribution(
            goalId: goalId,
            initialContribution: initialContribution,
          ),
        ),
      child: LogContributionSheet(initialContribution: initialContribution),
    ),
  );
}
