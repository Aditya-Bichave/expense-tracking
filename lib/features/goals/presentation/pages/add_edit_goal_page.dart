import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/goals/domain/entities/goal.dart';
import 'package:expense_tracker/features/goals/presentation/bloc/add_edit_goal/add_edit_goal_bloc.dart';
import 'package:expense_tracker/features/goals/presentation/widgets/goal_form.dart'; // Create this next
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class AddEditGoalPage extends StatelessWidget {
  final Goal? initialGoal; // Passed via GoRouter extra

  const AddEditGoalPage({super.key, this.initialGoal});

  @override
  Widget build(BuildContext context) {
    final bool isEditing = initialGoal != null;
    log.info(
      "[AddEditGoalPage] Building. Editing: $isEditing. Goal: ${initialGoal?.name}",
    );

    return BlocProvider<AddEditGoalBloc>(
      create: (_) => sl<AddEditGoalBloc>(param1: initialGoal),
      child: BlocListener<AddEditGoalBloc, AddEditGoalState>(
        listener: (context, state) {
          if (state.status == AddEditGoalStatus.success) {
            log.info("[AddEditGoalPage] Save successful. Popping.");
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    'Goal ${isEditing ? 'updated' : 'added'} successfully!',
                  ),
                  backgroundColor: context.kit.colors.success,
                ),
              );
            if (context.canPop()) context.pop();
          } else if (state.status == AddEditGoalStatus.error &&
              state.errorMessage != null) {
            log.warning("[AddEditGoalPage] Save error: ${state.errorMessage}");
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text('Error: ${plainMessage(state.errorMessage)}'),
                  backgroundColor: context.kit.colors.error,
                ),
              );
            context.read<AddEditGoalBloc>().add(const ClearGoalFormMessage());
          }
        },
        child: BridgeScaffold(
          appBar: AppBar(
            title: Text(isEditing ? 'Edit Goal' : 'Add Goal'),
            leading: IconButton(
              key: const ValueKey('button_close'),
              icon: const Icon(Icons.close),
              tooltip: 'Cancel',
              onPressed: () => context.pop(), // Close screen
            ),
          ),
          body: BlocBuilder<AddEditGoalBloc, AddEditGoalState>(
            builder: (context, state) {
              if (state.status == AddEditGoalStatus.loading) {
                return const Center(child: BridgeCircularProgressIndicator());
              }
              // Show form once initial state is processed
              return GoalForm(
                key: ValueKey(initialGoal?.id ?? 'new_goal'),
                initialGoal: state.initialGoal,
                onSubmit:
                    (name, targetAmount, targetDate, iconName, description) {
                      context.read<AddEditGoalBloc>().add(
                        SaveGoal(
                          name: name,
                          targetAmount: targetAmount,
                          targetDate: targetDate,
                          iconName: iconName,
                          description: description,
                        ),
                      );
                    },
              );
            },
          ),
        ),
      ),
    );
  }
}
