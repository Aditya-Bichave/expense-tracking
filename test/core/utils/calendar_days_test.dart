import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps midnight at midnight across a whole year', () {
    // Covers every clock change, whatever time zone the tests run in.
    final start = DateTime(2026);
    for (var i = 0; i < 366; i++) {
      final day = start.addDays(i);
      expect((day.hour, day.minute), (0, 0), reason: '$day');
      expect(day.addDays(-i), start);
    }
    expect(start.addDays(365), DateTime(2027));
  });

  test('rolls over months and keeps the time and UTC flag', () {
    expect(
      DateTime(2026, 1, 31, 9, 30).addDays(1),
      DateTime(2026, 2, 1, 9, 30),
    );
    expect(DateTime.utc(2026, 1, 31).addDays(1), DateTime.utc(2026, 2));
  });
}
