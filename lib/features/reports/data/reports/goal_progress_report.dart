import 'package:collection/collection.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_contribution_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/reports/data/reports/period_comparison.dart';
import 'package:expense_tracker/features/reports/domain/entities/report_data.dart';

class GoalProgressReport {
  const GoalProgressReport(this._goals, this._contributions);

  final GoalRepository _goals;
  final GoalContributionRepository _contributions;

  static const _daysPerMonth = 30.44;

  Result<GoalProgressReportData> build({List<String>? goalIds}) async {
    final (goalResult, contributionResult) = await (
      _goals.getGoals(includeArchived: false),
      _contributions.getAllContributions(),
    ).wait;

    return goalResult.flatMap((all) {
      final wanted = goalIds?.toSet() ?? const <String>{};
      final goals = [
        for (final goal in all)
          if (wanted.isEmpty || wanted.contains(goal.id)) goal,
      ];
      if (goals.isEmpty) {
        return const Right(GoalProgressReportData(progressData: []));
      }
      return contributionResult.map((contributions) {
        final byGoal = contributions.groupListsBy((c) => c.goalId);
        final noDeadline = DateTime(2100);
        return GoalProgressReportData(
          progressData:
              [
                for (final goal in goals)
                  () {
                    final pacing = _pacing(goal);
                    return GoalProgressData(
                      goal: goal,
                      contributions: byGoal[goal.id] ?? const [],
                      requiredDailySaving: pacing.daily,
                      requiredMonthlySaving: pacing.monthly,
                      estimatedCompletionDate: pacing.completion,
                    );
                  }(),
              ]..sort(
                (a, b) => (a.goal.targetDate ?? noDeadline).compareTo(
                  b.goal.targetDate ?? noDeadline,
                ),
              ),
        );
      });
    });
  }

  /// What has to be saved to reach [goal] by its target date. Infinite once
  /// that date has passed, and null if there is none.
  static ({double? daily, double? monthly, DateTime? completion}) _pacing(
    Goal goal,
  ) {
    final now = DateTime.now();
    if (goal.isAchieved ||
        goal.targetAmount <= 0 ||
        goal.totalSaved >= goal.targetAmount) {
      return (daily: 0, monthly: 0, completion: goal.achievedAt ?? now);
    }
    final targetDate = goal.targetDate;
    if (targetDate == null) {
      return (daily: null, monthly: null, completion: null);
    }
    // The target date itself is still a day to save on.
    final days = Bucket.day.unitsBefore(targetDate, now) + 1;
    if (days <= 0) {
      return (
        daily: double.infinity,
        monthly: double.infinity,
        completion: null,
      );
    }
    final daily = goal.amountRemaining / days;
    return (
      daily: daily,
      monthly: daily * _daysPerMonth,
      completion: now.addDays(days - 1),
    );
  }

  /// Contributions per day for the last [days] days, oldest first.
  Result<List<TimeSeriesDataPoint>> recentDailyContributions(
    String goalId,
    int days,
  ) async {
    final result = await _contributions.getContributionsForGoal(goalId);
    return result.map((contributions) {
      final amounts = <DateTime, double>{};
      for (final contribution in contributions) {
        final day = Bucket.day.startOf(contribution.date);
        amounts[day] = (amounts[day] ?? 0) + contribution.amount;
      }
      return lastDays(days, amounts);
    });
  }
}

/// One point for each of the last [days] days up to today, zero where
/// [amounts] has nothing for that day.
List<TimeSeriesDataPoint> lastDays(int days, Map<DateTime, double> amounts) {
  final today = Bucket.day.startOf(DateTime.now());
  return [
    for (var ago = days - 1; ago >= 0; ago--)
      TimeSeriesDataPoint(
        date: today.addDays(-ago),
        amount: ComparisonValue(
          currentValue: amounts[today.addDays(-ago)] ?? 0,
        ),
      ),
  ];
}
