import 'package:expense_tracker/core/utils/calendar_days.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

/// The no-spend challenge: seven days, lit up where nothing was spent.
class QuietWeek extends StatelessWidget {
  const QuietWeek({super.key, required this.days, required this.goal});

  /// Spending per day, oldest first, today last.
  final List<double> days;
  final int goal;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final quiet = days.where((spent) => spent == 0).length;
    final done = quiet >= goal;
    final today = DateTime.now();

    return LiquidGlass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  done
                      ? 'Challenge done: $quiet no-spend days'
                      : '$quiet of $goal no-spend days',
                  style: kit.typography.title,
                ),
              ),
              IconButton(
                tooltip: 'Aim for fewer days',
                onPressed: goal > 1
                    ? () => context.read<SavingsCubit>().setQuietGoal(goal - 1)
                    : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              IconButton(
                tooltip: 'Aim for more days',
                onPressed: goal < 7
                    ? () => context.read<SavingsCubit>().setQuietGoal(goal + 1)
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (index, spent) in days.indexed)
                _Day(
                  date: today.addDays(index - days.length + 1),
                  quiet: spent == 0,
                  isToday: index == days.length - 1,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.date, required this.quiet, required this.isToday});

  final DateTime date;
  final bool quiet;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return Semantics(
      label:
          '${DateFormat.EEEE().format(date)}: '
          '${quiet ? 'no spending' : 'spent'}',
      excludeSemantics: true,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutBack,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: quiet
                  ? kit.colors.primary
                  : kit.colors.textPrimary.withValues(alpha: 0.08),
              border: isToday
                  ? Border.all(color: kit.colors.textPrimary, width: 2)
                  : null,
            ),
            child: quiet
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: kit.colors.onPrimary,
                  )
                : null,
          ),
          const SizedBox(height: 6),
          Text(
            DateFormat.E().format(date).substring(0, 1),
            style: kit.typography.caption.copyWith(
              color: kit.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
