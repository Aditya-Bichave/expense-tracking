import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_section.dart';
import 'package:expense_tracker/ui_kit/components/lists/app_list_tile.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_switch.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_dialog.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_button.dart';

class SecuritySettingsSection extends StatefulWidget {
  const SecuritySettingsSection({super.key});

  @override
  State<SecuritySettingsSection> createState() =>
      _SecuritySettingsSectionState();
}

class _SecuritySettingsSectionState extends State<SecuritySettingsSection> {
  bool _biometricEnabled = false;
  final SecureStorageService _storage = sl<SecureStorageService>();

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final enabled = await _storage.isBiometricEnabled();
    if (mounted) setState(() => _biometricEnabled = enabled);
  }

  Future<void> _toggleBiometric(bool value) async {
    if (value) {
      final pin = await _storage.getPin();
      if (!mounted) return;
      if (pin == null) {
        final pinSet = await AppDialog.show<bool>(
          context: context,
          title: 'Set PIN',
          contentWidget: const PinSetupContent(),
        );
        if (!mounted) return;
        if (pinSet != true) return;
      }
    }
    await _storage.setBiometricEnabled(value);
    if (mounted) setState(() => _biometricEnabled = value);
  }

  Future<void> _changePin() async {
    await AppDialog.show(
      context: context,
      title: 'Change PIN',
      contentWidget: const PinSetupContent(isChange: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return AppSection(
      title: 'Security',
      child: Column(
        children: [
          AppListTile(
            leading: Icon(Icons.lock_outlined, color: kit.colors.textPrimary),
            title: Text('App Lock'),
            subtitle: Text('Require authentication to open app'),
            trailing: AppSwitch(
              value: _biometricEnabled,
              onChanged: _toggleBiometric,
            ),
          ),
          if (_biometricEnabled)
            AppListTile(
              leading: Icon(Icons.lock_reset, color: kit.colors.textPrimary),
              title: Text('Change PIN'),
              trailing: Icon(
                Icons.chevron_right,
                color: kit.colors.textSecondary,
              ),
              onTap: _changePin,
            ),
        ],
      ),
    );
  }
}

class PinSetupContent extends StatefulWidget {
  final bool isChange;
  const PinSetupContent({super.key, this.isChange = false});

  @override
  State<PinSetupContent> createState() => _PinSetupContentState();
}

/// Validates before closing, which [AppDialog]'s own confirm button cannot do.
class _PinSetupContentState extends State<PinSetupContent> {
  final _pinController = TextEditingController();
  final SecureStorageService _storage = sl<SecureStorageService>();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _pinController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          obscureText: true,
          hint: 'Enter 4-digit PIN',
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            BridgeTextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'Cancel',
                style: kit.typography.labelMedium.copyWith(
                  color: kit.colors.textSecondary,
                ),
              ),
            ),
            BridgeTextButton(
              onPressed: () async {
                final pin = _pinController.text;
                if (pin.length == 4 && int.tryParse(pin) != null) {
                  await _storage.savePin(pin);
                  if (context.mounted) Navigator.pop(context, true);
                } else {
                  if (context.mounted) {
                    AppToast.show(
                      context,
                      'PIN must be 4 digits',
                      type: AppToastType.error,
                    );
                  }
                }
              },
              child: Text(
                'Save',
                style: kit.typography.labelMedium.copyWith(
                  color: kit.colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
