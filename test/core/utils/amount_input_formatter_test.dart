import 'package:expense_tracker/core/utils/amount_input_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String type(String before, String after, {bool allowNegative = false}) =>
      AmountInputFormatter(allowNegative: allowNegative)
          .formatEditUpdate(
            TextEditingValue(text: before),
            TextEditingValue(text: after),
          )
          .text;

  test('lets amounts through', () {
    for (final text in ['', '1', '12.', '12,5', '12.50', '.5']) {
      expect(type('', text), text);
    }
  });

  test('stops letters and a third decimal', () {
    expect(type('12', '12a'), '12');
    expect(type('12.50', '12.505'), '12.50');
    expect(type('1', '-1'), '1');
  });

  test('understands a pasted amount', () {
    expect(type('', '1,234.50'), '1234.50');
    expect(type('', '€ 1.234,50'), '1234.50');
    expect(type('7', 'hello'), '7');
  });

  test('takes a minus only where a balance may be negative', () {
    expect(type('', '-', allowNegative: true), '-');
    expect(type('-1', '-12,5', allowNegative: true), '-12,5');
  });
}
