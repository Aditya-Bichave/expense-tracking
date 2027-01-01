import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/utils/logger.dart';

typedef Period = ({DateTime start, DateTime end});
typedef Result<T> = Future<Either<Failure, T>>;

/// The period of the same length that ends right before [period] starts.
Period previousPeriod(Period period) {
  final end = period.start.subtract(const Duration(microseconds: 1));
  return (start: end.subtract(period.end.difference(period.start)), end: end);
}

/// Runs [calculate] for [period] and, if [compare] is set, for the one before.
///
/// The comparison is an extra: when only that part fails, [merge] still gets
/// the current data, with null for the previous one.
Result<T> withPreviousPeriod<T>({
  required Period period,
  required bool compare,
  required Result<T> Function(Period period) calculate,
  required T Function(T current, T? previous, Period previousPeriod) merge,
}) async {
  final before = previousPeriod(period);
  final results = await Future.wait([
    calculate(period),
    if (compare) calculate(before),
  ]);
  final previous = compare
      ? results.last.fold((failure) {
          log.warning('[Reports] No comparison data: ${failure.message}');
          return null;
        }, (data) => data)
      : null;
  return results.first.map((current) => merge(current, previous, before));
}

/// Calendar units that report figures are grouped by.
enum Bucket {
  day,
  week,
  month,
  year;

  /// The first day of the unit [date] falls in. Weeks start on Monday.
  DateTime startOf(DateTime date) => switch (this) {
    Bucket.day => DateTime(date.year, date.month, date.day),
    Bucket.week => DateTime(
      date.year,
      date.month,
      date.day - (date.weekday - DateTime.monday),
    ),
    Bucket.month => DateTime(date.year, date.month),
    Bucket.year => DateTime(date.year),
  };

  /// How many units [date] lies before [end].
  ///
  /// Two periods never share dates, so this is what lines up "the last week" of
  /// one with "the last week" of the other. It counts from the end because the
  /// start of a previous month-long period can fall in the month before.
  int unitsBefore(DateTime end, DateTime date) => switch (this) {
    Bucket.day => _daysBetween(date, end),
    Bucket.week => _daysBetween(startOf(date), startOf(end)) ~/ 7,
    Bucket.month => (end.year - date.year) * 12 + end.month - date.month,
    Bucket.year => end.year - date.year,
  };

  // In UTC, where every day is 24 hours long.
  static int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
