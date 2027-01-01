import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bucket', () {
    test('weeks start on Monday, also across a month boundary', () {
      expect(Bucket.week.startOf(DateTime(2026, 3, 1)), DateTime(2026, 2, 23));
      expect(Bucket.week.startOf(DateTime(2026, 3, 2)), DateTime(2026, 3, 2));
    });

    test('lines up months, weeks and days counted from the end', () {
      final end = DateTime(2026, 3, 31, 23, 59);
      expect(Bucket.month.unitsBefore(end, DateTime(2025, 12, 1)), 3);
      expect(Bucket.year.unitsBefore(end, DateTime(2024)), 2);
      expect(Bucket.week.unitsBefore(end, DateTime(2026, 3, 23)), 1);
      expect(Bucket.day.unitsBefore(end, DateTime(2026, 3, 29)), 2);
    });
  });

  group('withPreviousPeriod', () {
    final period = (start: DateTime(2026, 2, 1), end: DateTime(2026, 2, 28));

    Future<Either<Failure, (int, int?)>> run(
      Map<int, Either<Failure, int>> byMonth, {
      bool compare = true,
    }) => withPreviousPeriod<int>(
      period: period,
      compare: compare,
      calculate: (p) async => byMonth[p.end.month]!,
      merge: (current, previous, _) => current * 100 + (previous ?? 0),
    ).then((r) => r.map((v) => (v ~/ 100, v % 100 == 0 ? null : v % 100)));

    test('hands both periods to merge', () async {
      expect(
        await run({2: const Right(5), 1: const Right(3)}),
        const Right<Failure, (int, int?)>((5, 3)),
      );
    });

    test('a failing comparison does not hide the current data', () async {
      expect(
        await run({2: const Right(5), 1: const Left(CacheFailure('x'))}),
        const Right<Failure, (int, int?)>((5, null)),
      );
    });

    test('a failing current period is a failure', () async {
      final result = await run({
        2: const Left(CacheFailure('x')),
      }, compare: false);
      expect(result.isLeft(), isTrue);
    });
  });
}
