import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/expenses/domain/entities/expense_payer.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime(2026, 4);

  group('ExpenseModel', () {
    final expense = ExpenseModel(
      id: 'e1',
      title: 'Lunch',
      amount: 15,
      date: date,
      accountId: 'a1',
      categoryId: 'food',
      isRecurring: true,
      merchantId: 'm1',
      groupId: 'g1',
      createdBy: 'u1',
      currency: 'INR',
      notes: 'n',
      receiptUrl: 'g1/r.jpg',
      clientGeneratedId: 'c1',
      payers: const [ExpensePayer(userId: 'u1', amountPaid: 15)],
    );

    test('changing the category keeps everything else', () {
      final copy = expense.withCategory(
        'travel',
        CategorizationStatus.categorized,
      );

      expect(copy.toJson(), {
        ...expense.toJson(),
        'categoryId': 'travel',
        'categorizationStatusValue': CategorizationStatus.categorized.value,
      });
      expect(copy.payers, expense.payers);
    });

    test('going to the trash and back changes nothing', () {
      final trashed = expense.withDeletedAt(date);
      expect(trashed.deletedAt, date);
      // Recategorizing must not take it out of the trash.
      expect(
        trashed.withCategory('x', CategorizationStatus.categorized).deletedAt,
        date,
      );
      expect(trashed.withDeletedAt(null).toJson(), expense.toJson());
    });
  });

  test('recategorized income stays recurring and keeps its merchant', () {
    final income = IncomeModel(
      id: 'i1',
      title: 'Salary',
      amount: 100,
      date: date,
      accountId: 'a1',
      isRecurring: true,
      merchantId: 'm1',
      notes: 'n',
    );

    final copy = income.withCategory(
      'job',
      CategorizationStatus.needsReview,
      0.5,
    );

    expect(copy.toJson(), {
      ...income.toJson(),
      'categoryId': 'job',
      'categorizationStatusValue': CategorizationStatus.needsReview.value,
      'confidenceScoreValue': 0.5,
    });
    expect(income.withDeletedAt(date).deletedAt, date);
  });
}
