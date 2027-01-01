import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/ui_kit/foundation/ui_enums.dart';

void main() {
  group('UiEnums', () {
    test('UiVariant has correct values', () {
      expect(UiVariant.values.length, 8);
      expect(UiVariant.values, [
        UiVariant.primary,
        UiVariant.secondary,
        UiVariant.ghost,
        UiVariant.destructive,
        UiVariant.destructiveSecondary,
        UiVariant.success,
        UiVariant.warning,
        UiVariant.info,
      ]);
    });
  });
}
