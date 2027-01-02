import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/add_expense/domain/models/add_expense_enums.dart';
import 'package:expense_tracker/features/add_expense/domain/models/payer_model.dart';
import 'package:expense_tracker/features/add_expense/domain/models/split_model.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_entity.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_member.dart';

class AddExpenseWizardState extends Equatable {
  // Screen 1: Numpad
  final double amountTotal;

  // Screen 2: Details
  final String description;
  final String? categoryId;
  final Category? selectedCategory;
  final String? groupId;
  final GroupEntity? selectedGroup;
  final List<GroupMember> groupMembers; // For calculating splits/payers
  final String? receiptLocalPath;
  final String? receiptCloudUrl;
  final bool isUploadingReceipt;
  final DateTime expenseDate;
  final String notes;

  /// Where a personal expense is paid from. Group expenses have none.
  final List<AssetAccount> accounts;
  final String? accountId;

  // Screen 3: Splits
  final SplitMode splitMode;
  final List<PayerModel> payers;
  final List<SplitModel> splits;
  final bool isSplitValid; // Calculated by engine

  // Meta
  final FormStatus status;
  final String? errorMessage;
  final String? currentUserId; // Needed for default payers/splits
  final String transactionId;
  final String currency; // Default INR or User's

  const AddExpenseWizardState({
    this.amountTotal = 0.0,
    this.description = '',
    this.categoryId,
    this.selectedCategory,
    this.groupId,
    this.selectedGroup,
    this.groupMembers = const [],
    this.receiptLocalPath,
    this.receiptCloudUrl,
    this.isUploadingReceipt = false,
    required this.expenseDate,
    this.notes = '',
    this.accounts = const [],
    this.accountId,
    this.splitMode = SplitMode.equal,
    this.payers = const [],
    this.splits = const [],
    this.isSplitValid = true,
    this.status = FormStatus.initial,
    this.errorMessage,
    this.currentUserId,
    required this.transactionId,
    this.currency = 'INR',
  });

  AddExpenseWizardState copyWith({
    double? amountTotal,
    String? description,
    String? categoryId,
    Category? selectedCategory,
    String? groupId,
    GroupEntity? selectedGroup,
    List<GroupMember>? groupMembers,
    String? receiptLocalPath,
    String? receiptCloudUrl,
    bool? isUploadingReceipt,
    DateTime? expenseDate,
    String? notes,
    List<AssetAccount>? accounts,
    String? accountId,
    SplitMode? splitMode,
    List<PayerModel>? payers,
    List<SplitModel>? splits,
    bool? isSplitValid,
    FormStatus? status,
    String? errorMessage,
    String? currentUserId,
    String? transactionId,
    String? currency,
    bool clearError = false,
    bool clearGroup = false,
    bool clearReceipt = false,
  }) {
    return AddExpenseWizardState(
      amountTotal: amountTotal ?? this.amountTotal,
      description: description ?? this.description,
      categoryId: categoryId ?? this.categoryId,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      groupId: clearGroup ? null : groupId ?? this.groupId,
      selectedGroup: clearGroup ? null : selectedGroup ?? this.selectedGroup,
      groupMembers: groupMembers ?? this.groupMembers,
      receiptLocalPath: clearReceipt
          ? null
          : receiptLocalPath ?? this.receiptLocalPath,
      receiptCloudUrl: clearReceipt
          ? null
          : receiptCloudUrl ?? this.receiptCloudUrl,
      isUploadingReceipt: isUploadingReceipt ?? this.isUploadingReceipt,
      expenseDate: expenseDate ?? this.expenseDate,
      notes: notes ?? this.notes,
      accounts: accounts ?? this.accounts,
      accountId: accountId ?? this.accountId,
      splitMode: splitMode ?? this.splitMode,
      payers: payers ?? this.payers,
      splits: splits ?? this.splits,
      isSplitValid: isSplitValid ?? this.isSplitValid,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentUserId: currentUserId ?? this.currentUserId,
      transactionId: transactionId ?? this.transactionId,
      currency: currency ?? this.currency,
    );
  }

  // Helper: To JSON Payload
  Map<String, dynamic> toApiPayload() {
    return {
      'p_group_id': groupId, // Null if personal
      'p_created_by': currentUserId, // Must be set
      'p_client_generated_id':
          transactionId, // Updated from p_transaction_id to match RPC
      'p_amount_total': amountTotal,
      'p_currency': currency,
      'p_description': description,
      'p_category_id': categoryId,
      'p_expense_date': expenseDate.toUtc().toIso8601String(),
      'p_notes': notes,
      'p_receipt_url': receiptCloudUrl, // New Field
      'p_payers': [for (final e in payers) e.toJson()],
      'p_splits': [for (final e in splits) e.toJson()],
    };
  }

  @override
  List<Object?> get props => [
    amountTotal,
    description,
    categoryId,
    selectedCategory,
    groupId,
    selectedGroup,
    groupMembers,
    receiptLocalPath,
    receiptCloudUrl,
    isUploadingReceipt,
    expenseDate,
    notes,
    accounts,
    accountId,
    splitMode,
    payers,
    splits,
    isSplitValid,
    status,
    errorMessage,
    currentUserId,
    currency,
    transactionId,
  ];
}
