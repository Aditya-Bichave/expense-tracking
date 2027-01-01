import 'package:expense_tracker/features/group_expenses/domain/split_equally.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the shares add up to the amount', () {
    expect(splitEqually(10, ['a', 'b', 'c']), {
      'a': 3.34,
      'b': 3.33,
      'c': 3.33,
    });
    for (final amount in [0.01, 99.99, 100.0, 1234.57]) {
      final shares = splitEqually(amount, ['a', 'b', 'c', 'd', 'e', 'f', 'g']);
      final cents = shares.values.fold(0, (sum, v) => sum + (v * 100).round());
      expect(cents, (amount * 100).round());
    }
  });
}
