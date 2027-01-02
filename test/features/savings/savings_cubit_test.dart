import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/goals/domain/repositories/goal_repository.dart';
import 'package:expense_tracker/features/recurring_transactions/domain/repositories/recurring_transaction_repository.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/transactions/domain/usecases/get_transactions_usecase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockTransactions extends Mock implements GetTransactionsUseCase {}

class _MockRecurring extends Mock implements RecurringTransactionRepository {}

class _MockGoals extends Mock implements GoalRepository {}

class _MockAccounts extends Mock implements AssetAccountRepository {}

void main() {
  late _MockTransactions transactions;
  late _MockRecurring recurring;
  late _MockGoals goals;
  late _MockAccounts accounts;
  late StreamController<DataChangedEvent> changes;
  late SharedPreferences prefs;

  setUpAll(() => registerFallbackValue(const GetTransactionsParams()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    transactions = _MockTransactions();
    recurring = _MockRecurring();
    goals = _MockGoals();
    accounts = _MockAccounts();
    changes = StreamController.broadcast();
    when(
      () => transactions(any()),
    ).thenAnswer((_) async => const Right(<TransactionEntity>[]));
    when(
      () => recurring.getRecurringRules(),
    ).thenAnswer((_) async => const Right([]));
    when(() => goals.getGoals()).thenAnswer((_) async => const Right([]));
    when(
      () => accounts.getAssetAccounts(),
    ).thenAnswer((_) async => const Right([]));
  });

  tearDown(() => changes.close());

  SavingsCubit create() => SavingsCubit(
    getTransactions: transactions,
    recurring: recurring,
    goals: goals,
    accounts: accounts,
    dataChanges: changes.stream,
    prefs: prefs,
    now: () => DateTime(2026, 6, 20),
  );

  test('a change during a load starts exactly one more', () async {
    final gate = Completer<Either<Failure, List<TransactionEntity>>>();
    var calls = 0;
    when(() => transactions(any())).thenAnswer((_) {
      calls++;
      return calls == 1 ? gate.future : Future.value(const Right([]));
    });
    final cubit = create();
    final load = cubit.load();
    changes
      ..add(
        const DataChangedEvent(
          type: DataChangeType.expense,
          reason: DataChangeReason.added,
        ),
      )
      ..add(
        const DataChangedEvent(
          type: DataChangeType.goal,
          reason: DataChangeReason.updated,
        ),
      );
    await pumpEventQueue();
    gate.complete(const Right([]));
    await load;
    await pumpEventQueue();
    expect(calls, 2);
    expect(cubit.state.snapshot, isNotNull);
    await cubit.close();
  });

  test('a failed load keeps what was shown and says so', () async {
    final cubit = create();
    await cubit.load();
    final before = cubit.state.snapshot;
    when(
      () => goals.getGoals(),
    ).thenAnswer((_) async => const Left(CacheFailure('broken')));
    await cubit.load();
    expect(cubit.state.failed, isTrue);
    expect(cubit.state.snapshot, before);
    await cubit.close();
  });

  test('remembers the quiet-day goal within a week', () async {
    final cubit = create();
    await cubit.setQuietGoal(12);
    expect(cubit.state.quietGoal, 7);
    await cubit.close();
    final next = create();
    expect(next.state.quietGoal, 7);
    await next.close();
  });
}
