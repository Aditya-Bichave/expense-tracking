import 'package:expense_tracker/features/add_expense/domain/logic/split_preview_engine.dart';
import 'package:expense_tracker/features/add_expense/domain/models/split_model.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_member.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_role.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SplitPreviewEngine', () {
    test(
      'calculateEqualSplits distributes remainder correctly (10.00 / 3)',
      () {
        final members = [
          GroupMember(
            id: '1',
            groupId: 'g1',
            userId: 'u1',
            role: GroupRole.member,
            joinedAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          GroupMember(
            id: '2',
            groupId: 'g1',
            userId: 'u2',
            role: GroupRole.member,
            joinedAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          GroupMember(
            id: '3',
            groupId: 'g1',
            userId: 'u3',
            role: GroupRole.member,
            joinedAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ];

        final splits = SplitPreviewEngine.calculateEqualSplits(10.00, members);

        expect(splits.length, 3);
        // 10.00 -> 1000 cents. 1000 / 3 = 333 remainder 1.
        // So first gets 3.34, others 3.33.
        expect(splits[0].computedAmount, 3.34);
        expect(splits[1].computedAmount, 3.33);
        expect(splits[2].computedAmount, 3.33);

        final total = splits.fold(0.0, (sum, s) => sum + s.computedAmount);
        expect(total, 10.00);
      },
    );

    test('validatePercent checks sum == 100', () {
      final validSplits = [
        SplitModel(
          userId: 'u1',
          shareType: SplitType.PERCENT,
          shareValue: 40,
          computedAmount: 40,
        ),
        SplitModel(
          userId: 'u2',
          shareType: SplitType.PERCENT,
          shareValue: 60,
          computedAmount: 60,
        ),
      ];
      expect(SplitPreviewEngine.validatePercent(validSplits), true);

      final invalidSplits = [
        SplitModel(
          userId: 'u1',
          shareType: SplitType.PERCENT,
          shareValue: 40,
          computedAmount: 40,
        ),
        SplitModel(
          userId: 'u2',
          shareType: SplitType.PERCENT,
          shareValue: 50,
          computedAmount: 50,
        ),
      ];
      expect(SplitPreviewEngine.validatePercent(invalidSplits), false);
    });

    test('validateExact checks sum == total', () {
      final splits = [
        SplitModel(
          userId: 'u1',
          shareType: SplitType.EXACT,
          shareValue: 10,
          computedAmount: 10,
        ),
        SplitModel(
          userId: 'u2',
          shareType: SplitType.EXACT,
          shareValue: 20,
          computedAmount: 20,
        ),
      ];
      expect(SplitPreviewEngine.validateExact(splits, 30.0), true);
      expect(SplitPreviewEngine.validateExact(splits, 40.0), false);
    });

    test('percent splits always add up to the total', () {
      SplitModel share(String id, double percent) => SplitModel(
        userId: id,
        shareType: SplitType.PERCENT,
        shareValue: percent,
        computedAmount: 0,
      );

      for (final total in [100.0, 10.01, 0.05]) {
        final splits = SplitPreviewEngine.calculatePercentSplits(total, [
          share('a', 100 / 3),
          share('b', 100 / 3),
          share('c', 100 / 3),
          share('none', 0),
        ]);
        final cents = splits.fold<int>(
          0,
          (sum, s) => sum + (s.computedAmount * 100).round(),
        );
        expect(cents, (total * 100).round(), reason: 'total $total');
        expect(splits.last.computedAmount, 0);
      }
    });

    test('incomplete percentages are left as entered', () {
      final splits = SplitPreviewEngine.calculatePercentSplits(100, const [
        SplitModel(
          userId: 'a',
          shareType: SplitType.PERCENT,
          shareValue: 30,
          computedAmount: 0,
        ),
      ]);
      expect(splits.single.computedAmount, 30);
    });

    List<SplitModel> shares(List<double> values) => [
      for (final (i, value) in values.indexed)
        SplitModel(
          userId: 'u$i',
          shareType: SplitType.SHARE,
          shareValue: value,
          computedAmount: 0,
        ),
    ];

    test('shares always add up to the total', () {
      List<double> split(double total, List<double> values) => [
        for (final s in SplitPreviewEngine.calculateShareSplits(
          total,
          shares(values),
        ))
          s.computedAmount,
      ];

      expect(split(10, [1, 1, 1]), [3.34, 3.33, 3.33]);
      expect(split(90, [2, 1]), [60, 30]);
      expect(split(10, [0, 1, 2]), [0, 3.34, 6.66]);
      expect(split(10, [0, 0]), [0, 0]);
    });
  });
}
