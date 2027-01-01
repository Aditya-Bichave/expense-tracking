extension CalendarDays on DateTime {
  /// The same time of day, [days] calendar days later (or earlier if negative).
  ///
  /// Adding a [Duration] counts hours instead. When the clocks change that is
  /// an hour off, which can be the wrong day and never equals a midnight key.
  DateTime addDays(int days) => isUtc
      ? add(Duration(days: days))
      : DateTime(
          year,
          month,
          day + days,
          hour,
          minute,
          second,
          millisecond,
          microsecond,
        );
}
