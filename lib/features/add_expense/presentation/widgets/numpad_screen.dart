import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_bloc.dart';
import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_event.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_nav_bar.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_border_radius.dart';

class NumpadScreen extends StatefulWidget {
  final VoidCallback onNext;

  const NumpadScreen({super.key, required this.onNext});

  @override
  State<NumpadScreen> createState() => _NumpadScreenState();
}

class _NumpadScreenState extends State<NumpadScreen> {
  String _amountStr = '0';

  @override
  void initState() {
    super.initState();
    final stateAmount = context.read<AddExpenseWizardBloc>().state.amountTotal;
    if (stateAmount > 0) {
      _amountStr = stateAmount.toStringAsFixed(2);
      if (_amountStr.endsWith('.00')) {
        _amountStr = _amountStr.substring(0, _amountStr.length - 3);
      }
    }
  }

  void _handleInput(String input) {
    setState(() {
      if (_amountStr == '0' && input != '.') {
        _amountStr = input;
      } else {
        if (input == '.' && _amountStr.contains('.')) return;
        if (_amountStr.length >= 12) return;
        // Limit decimals to 2
        if (_amountStr.contains('.')) {
          final parts = _amountStr.split('.');
          if (parts.length > 1 && parts[1].length >= 2) return;
        }
        _amountStr += input;
      }
    });
    _updateBloc();
  }

  void _handleBackspace() {
    setState(() {
      if (_amountStr.length > 1) {
        _amountStr = _amountStr.substring(0, _amountStr.length - 1);
      } else {
        _amountStr = '0';
      }
    });
    _updateBloc();
  }

  void _updateBloc() {
    final amount = double.tryParse(_amountStr) ?? 0.0;
    context.read<AddExpenseWizardBloc>().add(AmountChanged(amount));
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return AppScaffold(
      appBar: AppNavBar(
        title: 'Enter Amount',
        centerTitle: true,
        leading: CloseButton(
          onPressed: () => Navigator.of(context).canPop()
              ? Navigator.of(context).pop()
              : context.go(RouteNames.dashboard),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: kit.spacing.hLg,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      context.watch<SettingsBloc?>()?.state.currencySymbol ??
                          '',
                      style: kit.typography.title.copyWith(
                        color: kit.colors.textSecondary,
                      ),
                    ),
                    kit.spacing.wXs,
                    Text(
                      _amountStr,
                      style: kit.typography.display.copyWith(
                        fontWeight: FontWeight.bold,
                        color: kit.colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _buildNumpad(context),
          // Below the keys: a floating button would lie on some of them.
          Padding(
            padding: kit.spacing.allLg,
            child: AppButton(
              onPressed: (double.tryParse(_amountStr) ?? 0) > 0
                  ? widget.onNext
                  : null,
              label: 'Next',
              isFullWidth: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNumpad(BuildContext context) {
    final kit = context.kit;
    return Container(
      padding: kit.spacing.hXxl,
      height: 350,
      child: Column(
        children: [
          _row(context, ['1', '2', '3']),
          _row(context, ['4', '5', '6']),
          _row(context, ['7', '8', '9']),
          _row(context, ['.', '0', '<']),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<String> keys) {
    return Expanded(
      child: Row(
        children: [for (final k in keys) Expanded(child: _key(context, k))],
      ),
    );
  }

  Widget _key(BuildContext context, String key) {
    final kit = context.kit;

    if (key == '<') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _handleBackspace,
          onLongPress: () {
            setState(() => _amountStr = '0');
            _updateBloc();
          },
          borderRadius: BridgeBorderRadius.circular(50),
          child: Center(
            child: Icon(
              Icons.backspace_outlined,
              color: kit.colors.textPrimary,
              size: 28,
              semanticLabel: 'Delete the last digit',
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleInput(key),
        borderRadius: BridgeBorderRadius.circular(50),
        child: Center(
          child: Text(
            key,
            style: kit.typography.display.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w400,
              color: kit.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
