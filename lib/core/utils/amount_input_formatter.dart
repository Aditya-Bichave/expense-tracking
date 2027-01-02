import 'package:expense_tracker/core/utils/currency_parser.dart';
import 'package:flutter/services.dart';

/// Lets through amounts with up to two decimals, after a point or a comma.
/// A pasted "1,234.50" or "€ 1.234,50" is understood instead of cut off.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter({this.allowNegative = false});

  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (RegExp(r'^-?\d*[.,]?\d{0,2}$').hasMatch(newValue.text) &&
        (allowNegative || !newValue.text.startsWith('-'))) {
      return newValue;
    }
    final isPaste = newValue.text.length - oldValue.text.length > 1;
    final pasted = isPaste ? parseCurrency(newValue.text, '') : double.nan;
    if (pasted.isNaN || (pasted < 0 && !allowNegative)) return oldValue;
    final text = pasted.toStringAsFixed(2);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
