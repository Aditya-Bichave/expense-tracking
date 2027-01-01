import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fallback = 'Something went wrong. Please try again.';
  for (final (raw, shown) in [
    (null, fallback),
    ('', fallback),
    ('HiveError: Box has already been closed.', fallback),
    ("Bad state: No element", fallback),
    ('Exception: disk', fallback),
    ('Please enter a name.', 'Please enter a name.'),
    ('Budget "Food (home)" exists.', 'Budget "Food (home)" exists.'),
    (
      'Database Error: Failed to get accounts: HiveError: Box is closed.',
      'Failed to get accounts',
    ),
    (
      'Failed to load budgets: CacheFailure(Failed to get budgets: '
          'HiveError: Box is closed.)',
      'Failed to load budgets: Failed to get budgets',
    ),
    ('CacheFailure(Nothing saved)', 'Nothing saved'),
    (
      'Could not save: PlatformException(denied, no access, null, null)',
      'Could not save',
    ),
  ]) {
    test('"$raw"', () => expect(plainMessage(raw), shown));
  }

  test('a place can bring its own fallback', () {
    expect(plainMessage(null, 'Not saved'), 'Not saved');
  });
}
