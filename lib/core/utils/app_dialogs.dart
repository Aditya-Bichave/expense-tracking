import 'package:flutter/material.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_alert_dialog.dart';

class AppDialogs {
  // --- CORRECTED: context is the first positional argument ---
  static Future<bool?> showConfirmation(
    BuildContext context, {
    required String title,
    required String content,
    required String confirmText,
    String cancelText = 'Cancel',
    Color? confirmColor,
    bool barrierDismissible = false,
  }) async {
    // ----------------------------------------------------------
    final theme = Theme.of(context);
    return showDialog<bool>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (BuildContext ctx) {
        return BridgeAlertDialog(
          title: Text(title),
          content: Text(content, style: theme.textTheme.bodyMedium),
          actions: <Widget>[
            BridgeTextButton(
              child: Text(cancelText),
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            BridgeTextButton(
              style: TextButton.styleFrom(
                foregroundColor: confirmColor ?? theme.colorScheme.primary,
              ),
              child: Text(confirmText),
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );
  }

  static void showSuccessSnackbar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  static void showErrorDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (context) => BridgeAlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          BridgeTextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
