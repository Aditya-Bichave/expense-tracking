import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_state.dart';

abstract class AddExpenseRepository {
  Future<void> createExpense(AddExpenseWizardState state);
  // The state.toApiPayload() handles the JSON construction.
}
