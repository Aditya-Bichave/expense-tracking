import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:local_auth/local_auth.dart';
import 'package:expense_tracker/core/auth/pin_guard.dart';
import 'package:expense_tracker/core/auth/session_cubit.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';

import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_gap.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_safe_area.dart';
import 'package:expense_tracker/ui_kit/components/typography/app_text.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_icon_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_dialog.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/foundation/ui_enums.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_decoration.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final LocalAuthentication auth = LocalAuthentication();
  final PinGuard _pinGuard = PinGuard(sl<SecureStorageService>());
  String enteredPin = '';
  bool _canCheckBiometrics = false;
  bool _verifying = false;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
    _authenticate();
  }

  Future<void> _checkBiometrics() async {
    try {
      final canCheck = await auth.canCheckBiometrics;
      if (mounted) setState(() => _canCheckBiometrics = canCheck);
    } catch (e, s) {
      log.severe('Silent failure: $e\n$s');
    }
  }

  Future<void> _authenticate() async {
    if (!mounted) return;
    try {
      final authenticated = await auth.authenticate(
        localizedReason: 'Authenticate to unlock',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      if (authenticated && mounted) {
        context.read<SessionCubit>().unlock();
      }
    } catch (e) {
      // The PIN keypad stays available.
      log.info('Biometric unlock unavailable: $e');
    }
  }

  void _onPinDigit(String digit) {
    if (_verifying) return;
    HapticFeedback.selectionClick();
    if (enteredPin.length < 4) {
      setState(() {
        enteredPin += digit;
      });
      if (enteredPin.length == 4) {
        _verifyPin();
      }
    }
  }

  void _onDeleteDigit() {
    HapticFeedback.selectionClick();
    if (enteredPin.isNotEmpty) {
      setState(() {
        enteredPin = enteredPin.substring(0, enteredPin.length - 1);
      });
    }
  }

  Future<void> _verifyPin() async {
    final pin = enteredPin;
    setState(() => _verifying = true);
    final PinResult result;
    try {
      result = await _pinGuard.verify(pin);
    } catch (e, s) {
      log.severe('PIN check failed: $e\n$s');
      if (!mounted) return;
      _clearPin();
      AppToast.show(
        context,
        'Could not check the PIN. Try again.',
        type: AppToastType.error,
      );
      return;
    }
    if (!mounted) return;
    _clearPin();

    switch (result) {
      case PinAccepted():
        context.read<SessionCubit>().unlock();
      case PinRejected():
        AppToast.show(context, 'Incorrect PIN', type: AppToastType.error);
      case PinLockedOut(:final until):
        final seconds = until.difference(DateTime.now()).inSeconds + 1;
        final wait = seconds > 60
            ? '${(seconds / 60).ceil()} minutes'
            : '$seconds seconds';
        AppToast.show(
          context,
          'Too many wrong PINs. Try again in $wait.',
          type: AppToastType.error,
        );
      case PinMissing():
        log.severe('PIN verification attempted but no PIN is saved.');
        _showMissingPinDialog();
    }
  }

  void _clearPin() {
    setState(() {
      enteredPin = '';
      _verifying = false;
    });
  }

  void _showMissingPinDialog() {
    AppDialog.show(
      context: context,
      title: 'Security Configuration Error',
      content:
          'Your security PIN is missing or corrupted. You need to log out and set it up again.',
      confirmLabel: 'Logout & Reset',
      onConfirm: () {
        Navigator.of(context).pop();
        context.read<AuthBloc>().add(AuthLogoutRequested());
      },
      isDestructive: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return AppScaffold(
      body: AppSafeArea(
        child: Column(
          children: [
            const Spacer(),
            Icon(Icons.lock, size: 64, color: kit.colors.primary),
            AppGap.md(context),
            const AppText('App Locked', style: AppTextStyle.headline),
            AppGap.lg(context),
            Semantics(
              label: '${enteredPin.length} of 4 digits entered',
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  return Container(
                    margin: context.space.hSm,
                    width: 20,
                    height: 20,
                    decoration: BridgeDecoration(
                      shape: BoxShape.circle,
                      color: index < enteredPin.length
                          ? kit.colors.primary
                          : kit.colors.surfaceContainer,
                      border: Border.all(color: kit.colors.borderSubtle),
                    ),
                  );
                }),
              ),
            ),
            const Spacer(),
            if (_canCheckBiometrics) ...[
              AppButton(
                onPressed: _authenticate,
                label: 'Use Biometrics',
                icon: const Icon(Icons.fingerprint),
                variant: UiVariant.secondary,
              ),
              AppGap.md(context),
            ],
            _buildKeypad(kit),
            AppGap.md(context),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypad(dynamic kit) {
    return Column(
      children: [
        _buildRow(kit, ['1', '2', '3']),
        _buildRow(kit, ['4', '5', '6']),
        _buildRow(kit, ['7', '8', '9']),
        _buildRow(kit, [null, '0', 'back']),
      ],
    );
  }

  Widget _buildRow(dynamic kit, List<dynamic> items) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: items.map((item) {
        if (item == null) {
          return const SizedBox(width: 80, height: 80);
        }
        if (item == 'back') {
          return SizedBox(
            width: 80,
            height: 80,
            child: Semantics(
              label: 'Delete digit',
              child: AppIconButton(
                onPressed: _onDeleteDigit,
                icon: const Icon(Icons.backspace_outlined),
                // variant and size removed as per AppIconButton definition
              ),
            ),
          );
        }
        return Container(
          width: 80,
          height: 80,
          margin: context.space.allSm,
          child: BridgeTextButton(
            style: TextButton.styleFrom(
              shape: const CircleBorder(),
              backgroundColor: kit.colors.surfaceContainer,
              foregroundColor: kit.colors.textPrimary,
            ),
            onPressed: () => _onPinDigit(item),
            child: Text(item, style: kit.typography.headline),
          ),
        );
      }).toList(),
    );
  }
}
