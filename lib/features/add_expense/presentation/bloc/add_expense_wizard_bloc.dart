import 'package:expense_tracker/features/expenses/domain/usecases/add_expense.dart';
import 'package:expense_tracker/features/expenses/domain/entities/expense.dart';
import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'dart:io';
import 'package:bloc/bloc.dart';
import 'package:expense_tracker/features/add_expense/domain/repositories/add_expense_repository.dart';
import 'package:expense_tracker/features/add_expense/domain/logic/split_preview_engine.dart';
import 'package:expense_tracker/features/groups/domain/repositories/groups_repository.dart';
import 'package:expense_tracker/core/services/image_compression_service.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/add_expense/domain/models/add_expense_enums.dart';
import 'package:expense_tracker/features/add_expense/domain/models/split_model.dart';
import 'package:expense_tracker/features/add_expense/domain/models/payer_model.dart';
import 'package:expense_tracker/features/profile/data/models/profile_model.dart';
import 'package:hive_ce/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'add_expense_wizard_event.dart';
import 'add_expense_wizard_state.dart';

class AddExpenseWizardBloc
    extends Bloc<AddExpenseWizardEvent, AddExpenseWizardState> {
  final AddExpenseRepository repository;
  final GroupsRepository groupsRepository;
  final String currentUserId;
  final SplitPreviewEngine splitEngine;
  final ImageCompressionService imageCompressionService;
  final SupabaseClient supabase;
  final Uuid uuid;
  final Box<ProfileModel> profileBox;
  final AddExpenseUseCase addExpense;
  final AssetAccountRepository accountRepository;

  AddExpenseWizardBloc({
    required this.repository,
    required this.groupsRepository,
    required this.currentUserId,
    required this.splitEngine,
    required this.imageCompressionService,
    required this.supabase,
    required this.profileBox,
    required this.addExpense,
    required this.accountRepository,
    this.uuid = const Uuid(),
  }) : super(
         AddExpenseWizardState(
           expenseDate: DateTime.now(),
           currentUserId: currentUserId,
           transactionId: uuid.v4(),
         ),
       ) {
    on<WizardStarted>(_onWizardStarted);
    on<AmountChanged>(_onAmountChanged);
    on<DescriptionChanged>(_onDescriptionChanged);
    on<CategorySelected>(_onCategorySelected);
    on<AccountsRequested>(_onAccountsRequested);
    on<AccountSelected>(
      (event, emit) => emit(state.copyWith(accountId: event.accountId)),
    );
    on<GroupSelected>(_onGroupSelected);
    on<DateChanged>(_onDateChanged);
    on<NotesChanged>(_onNotesChanged);
    on<ReceiptSelected>(_onReceiptSelected);
    on<SplitModeChanged>(_onSplitModeChanged);
    on<SplitValueChanged>(_onSplitValueChanged);
    on<SinglePayerSelected>(_onSinglePayerSelected);
    on<SubmitExpense>(_onSubmitExpense);
    on<ClearWizardMessage>(_onClearMessage);
  }

  void _onClearMessage(
    ClearWizardMessage event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    if (state.status == FormStatus.error ||
        state.status == FormStatus.success) {
      emit(state.copyWith(status: FormStatus.initial, clearError: true));
    } else {
      emit(state.copyWith(clearError: true));
    }
  }

  void _onWizardStarted(
    WizardStarted event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    String currency = 'INR';
    try {
      currency = profileBox.get(currentUserId)?.currency ?? currency;
    } catch (e, s) {
      // Not worth stopping for: it can still be added.
      log.warning('Failed to read the profile: $e\n$s');
    }

    emit(
      state.copyWith(
        status: FormStatus.initial,
        transactionId: uuid.v4(),
        expenseDate: DateTime.now(),
        currency: currency,
      ),
    );
    add(const AccountsRequested());
  }

  Future<void> _onAccountsRequested(
    AccountsRequested event,
    Emitter<AddExpenseWizardState> emit,
  ) async {
    final result = await accountRepository.getAssetAccounts();
    result.fold(
      (failure) => log.warning('Failed to load accounts: $failure'),
      (accounts) => emit(
        state.copyWith(
          accounts: accounts,
          accountId: state.accountId ?? accounts.firstOrNull?.id,
        ),
      ),
    );
  }

  void _onAmountChanged(
    AmountChanged event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    emit(state.copyWith(amountTotal: event.amount));
    _recalculateSplits(emit);
  }

  void _onDescriptionChanged(
    DescriptionChanged event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    emit(state.copyWith(description: event.description));
  }

  void _onCategorySelected(
    CategorySelected event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    emit(
      state.copyWith(
        selectedCategory: event.category,
        categoryId: event.category.id,
      ),
    );
  }

  Future<void> _onGroupSelected(
    GroupSelected event,
    Emitter<AddExpenseWizardState> emit,
  ) async {
    final group = event.group;
    if (group == null) {
      emit(
        state.copyWith(
          clearGroup: true,
          clearReceipt: true, // personal expenses have no receipts
          isUploadingReceipt: false,
          groupMembers: [],
          payers: [],
          splits: [],
          isSplitValid: true,
          splitMode: SplitMode.equal,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        selectedGroup: group,
        groupId: group.id,
        // A receipt is stored in the folder of its group.
        clearReceipt: group.id != state.groupId,
        isUploadingReceipt:
            group.id == state.groupId && state.isUploadingReceipt,
        currency: group.currency,
        splitMode: SplitMode.equal,
        // Nobody from the group chosen before may end up in this one.
        groupMembers: [],
        payers: [],
        splits: [],
        isSplitValid: false,
      ),
    );

    final result = await groupsRepository.getGroupMembers(group.id);
    // Another group was chosen while this one was loading.
    if (state.groupId != group.id) return;
    result.fold(
      (failure) {
        log.warning('Failed to load group members: $failure');
        emit(
          state.copyWith(
            status: FormStatus.error,
            errorMessage:
                'The people in this group could not be loaded. Choose it again.',
          ),
        );
      },
      (members) {
        emit(state.copyWith(groupMembers: members));
        _setDefaultSplits(emit);
      },
    );
  }

  void _setDefaultSplits(Emitter<AddExpenseWizardState> emit) {
    final payer = PayerModel(
      userId: currentUserId,
      amountPaid: state.amountTotal,
    );
    final splits = SplitPreviewEngine.calculateEqualSplits(
      state.amountTotal,
      state.groupMembers,
    );

    emit(
      state.copyWith(
        payers: [payer],
        splits: splits,
        isSplitValid: splits.isNotEmpty,
      ),
    );
  }

  void _recalculateSplits(Emitter<AddExpenseWizardState> emit) {
    if (state.groupId == null) return;

    // Recalculate computed amounts
    List<SplitModel> newSplits = [];
    if (state.splitMode == SplitMode.equal) {
      newSplits = SplitPreviewEngine.calculateEqualSplits(
        state.amountTotal,
        state.groupMembers,
      );
    } else if (state.splitMode == SplitMode.percent) {
      newSplits = SplitPreviewEngine.calculatePercentSplits(
        state.amountTotal,
        state.splits,
      );
    } else if (state.splitMode == SplitMode.shares) {
      newSplits = SplitPreviewEngine.calculateShareSplits(
        state.amountTotal,
        state.splits,
      );
    } else {
      // Exact: No auto-calculation on total change
      newSplits = state.splits;
    }

    // Whoever pays alone pays all of it.
    if (state.payers.length == 1) {
      final updatedPayer = PayerModel(
        userId: state.payers.first.userId,
        amountPaid: state.amountTotal,
      );
      emit(state.copyWith(payers: [updatedPayer]));
    }

    emit(state.copyWith(splits: newSplits));
    _validateSplits(emit, newSplits);
  }

  void _validateSplits(
    Emitter<AddExpenseWizardState> emit,
    List<SplitModel> splits,
  ) {
    bool valid = splits.isNotEmpty;
    if (state.splitMode == SplitMode.percent) {
      valid = SplitPreviewEngine.validatePercent(splits);
    } else if (state.splitMode == SplitMode.exact) {
      valid = SplitPreviewEngine.validateExact(splits, state.amountTotal);
    } else if (state.splitMode == SplitMode.shares) {
      valid = splits.any((split) => split.shareValue > 0);
    }
    emit(state.copyWith(isSplitValid: valid));
  }

  void _onDateChanged(DateChanged event, Emitter<AddExpenseWizardState> emit) {
    // The picker gives midnight. Keeping the time keeps the order of the day.
    final time = state.expenseDate;
    emit(
      state.copyWith(
        expenseDate: DateTime(
          event.date.year,
          event.date.month,
          event.date.day,
          time.hour,
          time.minute,
          time.second,
        ),
      ),
    );
  }

  void _onNotesChanged(
    NotesChanged event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    emit(state.copyWith(notes: event.notes));
  }

  Future<void> _onReceiptSelected(
    ReceiptSelected event,
    Emitter<AddExpenseWizardState> emit,
  ) async {
    emit(
      state.copyWith(
        isUploadingReceipt: true,
        receiptLocalPath: event.localPath,
      ),
    );

    try {
      final compressedFile = await imageCompressionService.compressImage(
        event.localPath,
      );
      if (compressedFile == null) {
        emit(
          state.copyWith(
            isUploadingReceipt: false,
            clearReceipt: true,
            status: FormStatus.error,
            errorMessage: 'This picture could not be read. Try another one.',
          ),
        );
        return;
      }

      final fileExt = compressedFile.path.split('.').last;
      final fileName = '${state.transactionId}.$fileExt';
      final pathPrefix = state.groupId ?? 'personal';
      final uploadPath = '$pathPrefix/$fileName';

      await supabase.storage
          .from('receipts')
          .upload(
            uploadPath,
            File(compressedFile.path),
            fileOptions: const FileOptions(upsert: true),
          );

      // The bucket is private, so the path is stored rather than a URL.
      // The receipt went away with the group it was stored for.
      if (state.receiptLocalPath != event.localPath) return;
      emit(
        state.copyWith(isUploadingReceipt: false, receiptCloudUrl: uploadPath),
      );
    } catch (e) {
      log.severe('Receipt upload failed: $e');
      // Offline, for example. The sync uploads it together with the expense.
      emit(state.copyWith(isUploadingReceipt: false));
    }
  }

  void _onSplitModeChanged(
    SplitModeChanged event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    emit(state.copyWith(splitMode: event.mode));

    List<SplitModel> newSplits = [];
    if (event.mode == SplitMode.equal) {
      newSplits = SplitPreviewEngine.calculateEqualSplits(
        state.amountTotal,
        state.groupMembers,
      );
    } else {
      // Init with defaults
      newSplits = state.groupMembers.map((m) {
        return SplitModel(
          userId: m.userId,
          shareType: _getSplitTypeFromMode(event.mode),
          shareValue: event.mode == SplitMode.shares
              ? 1.0
              : (event.mode == SplitMode.percent
                    ? (100.0 / state.groupMembers.length)
                    : 0.0),
          computedAmount: 0.0,
        );
      }).toList();

      if (event.mode == SplitMode.percent) {
        newSplits = SplitPreviewEngine.calculatePercentSplits(
          state.amountTotal,
          newSplits,
        );
      } else if (event.mode == SplitMode.shares) {
        newSplits = SplitPreviewEngine.calculateShareSplits(
          state.amountTotal,
          newSplits,
        );
      }
    }

    emit(state.copyWith(splits: newSplits));
    _validateSplits(emit, newSplits);
  }

  SplitType _getSplitTypeFromMode(SplitMode mode) {
    switch (mode) {
      case SplitMode.equal:
        return SplitType.EQUAL;
      case SplitMode.exact:
        return SplitType.EXACT;
      case SplitMode.percent:
        return SplitType.PERCENT;
      case SplitMode.shares:
        return SplitType.SHARE;
    }
  }

  void _onSplitValueChanged(
    SplitValueChanged event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    final newSplits = state.splits.map((s) {
      if (s.userId == event.userId) {
        return s.copyWith(shareValue: event.value);
      }
      return s;
    }).toList();

    // Recalculate computed amounts
    List<SplitModel> calculatedSplits = newSplits;
    if (state.splitMode == SplitMode.percent) {
      calculatedSplits = SplitPreviewEngine.calculatePercentSplits(
        state.amountTotal,
        newSplits,
      );
    } else if (state.splitMode == SplitMode.shares) {
      calculatedSplits = SplitPreviewEngine.calculateShareSplits(
        state.amountTotal,
        newSplits,
      );
    } else if (state.splitMode == SplitMode.exact) {
      calculatedSplits = newSplits
          .map((s) => s.copyWith(computedAmount: s.shareValue))
          .toList();
    }

    emit(state.copyWith(splits: calculatedSplits));
    _validateSplits(emit, calculatedSplits);
  }

  void _onSinglePayerSelected(
    SinglePayerSelected event,
    Emitter<AddExpenseWizardState> emit,
  ) {
    final payer = PayerModel(
      userId: event.userId,
      amountPaid: state.amountTotal,
    );
    emit(state.copyWith(payers: [payer]));
  }

  Future<void> _onSubmitExpense(
    SubmitExpense event,
    Emitter<AddExpenseWizardState> emit,
  ) async {
    // A second tap would save it, and close the page, twice.
    if (state.status == FormStatus.processing) return;
    if (state.amountTotal <= 0) {
      emit(
        state.copyWith(
          status: FormStatus.error,
          errorMessage: "Amount must be > 0",
        ),
      );
      return;
    }
    if (!state.isSplitValid && state.groupId != null) {
      emit(
        state.copyWith(
          status: FormStatus.error,
          errorMessage: "Invalid splits",
        ),
      );
      return;
    }

    if (state.groupId == null && state.accountId == null) {
      emit(
        state.copyWith(
          status: FormStatus.error,
          errorMessage: 'Add an account to pay from first',
        ),
      );
      return;
    }

    emit(state.copyWith(status: FormStatus.processing));

    try {
      AddExpenseWizardState finalState = state;
      if (state.description.trim().isEmpty) {
        finalState = finalState.copyWith(
          description: state.selectedCategory?.name ?? 'Expense',
        );
      }

      if (finalState.groupId == null) {
        await _savePersonal(finalState);
      } else {
        await repository.createExpense(finalState);
      }
      emit(finalState.copyWith(status: FormStatus.success));
    } catch (e) {
      log.severe("Submit failed: $e");
      emit(
        state.copyWith(
          status: FormStatus.error,
          errorMessage: 'Could not save the expense. Try again.',
        ),
      );
    }
  }

  /// Personal data stays on the device; only group expenses go to the server.
  Future<void> _savePersonal(AddExpenseWizardState expense) async {
    final notes = expense.notes.trim();
    final result = await addExpense(
      AddExpenseParams(
        Expense(
          id: expense.transactionId,
          title: expense.description.trim(),
          amount: expense.amountTotal,
          date: expense.expenseDate,
          category: expense.selectedCategory,
          accountId: expense.accountId!,
          status: expense.selectedCategory == null
              ? CategorizationStatus.uncategorized
              : CategorizationStatus.categorized,
          notes: notes.isEmpty ? null : notes,
        ),
      ),
    );
    result.fold((failure) => throw StateError(failure.message), (_) {
      publishDataChangedEvent(
        type: DataChangeType.expense,
        reason: DataChangeReason.added,
      );
    });
  }
}
