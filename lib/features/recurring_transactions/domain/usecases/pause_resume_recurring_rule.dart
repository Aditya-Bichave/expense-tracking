import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_schedule.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/usecases/usecase.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/entities/recurring_rule_enums.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/usecases/update_recurring_rule.dart';

class PauseResumeRecurringRule implements UseCase<void, String> {
  final RecurringTransactionRepository repository;
  final UpdateRecurringRule updateRecurringRule;

  PauseResumeRecurringRule({
    required this.repository,
    required this.updateRecurringRule,
  });

  @override
  Future<Either<Failure, void>> call(String ruleId) async {
    final ruleOrFailure = await repository.getRecurringRuleById(ruleId);
    return ruleOrFailure.fold((failure) => Left(failure), (rule) async {
      if (rule.status == RuleStatus.completed) {
        return const Left(ValidationFailure('This one has already ended.'));
      }
      final newStatus = rule.status == RuleStatus.active
          ? RuleStatus.paused
          : RuleStatus.active;
      // What fell into the break is skipped, not booked all at once.
      var next = rule.nextOccurrenceDate;
      if (newStatus == RuleStatus.active) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        while (next.isBefore(today)) {
          next = rule.occurrenceAfter(next);
        }
      }
      final updatedRule = rule.copyWith(
        status: newStatus,
        nextOccurrenceDate: next,
      );
      return await updateRecurringRule(updatedRule);
    });
  }
}
