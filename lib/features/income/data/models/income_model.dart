import 'package:expense_tracker/features/categories/domain/entities/categorization_status.dart';
import 'package:hive_ce/hive.dart';
import 'package:expense_tracker/features/income/domain/entities/income.dart';
import 'package:json_annotation/json_annotation.dart';

part 'income_model.g.dart';

@JsonSerializable()
@HiveType(typeId: 2) // Keep existing typeId
class IncomeModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final double amount;

  @HiveField(3)
  final DateTime date;

  @HiveField(4) // Reuse index 4
  @JsonKey(includeIfNull: false)
  final String? categoryId; // NEW: Link to CategoryModel.id

  @HiveField(5)
  final String accountId; // Keep index 5

  @HiveField(6)
  final String? notes; // Keep index 6

  @HiveField(7) // NEW Index
  @JsonKey(
    defaultValue: 'uncategorized',
    toJson: _categorizationStatusToJson,
    fromJson: _categorizationStatusFromJson,
  )
  final String categorizationStatusValue; // NEW: Store enum value string

  @HiveField(8) // NEW Index
  @JsonKey(includeIfNull: false)
  final double? confidenceScoreValue; // NEW: Store confidence score

  @HiveField(9) // NEW Index
  @JsonKey(defaultValue: false)
  final bool isRecurring;

  @HiveField(10) // NEW Index
  @JsonKey(includeIfNull: false)
  final String? merchantId; // NEW: Merchant ID

  @HiveField(11)
  @JsonKey(includeIfNull: false)
  final DateTime? deletedAt;

  // Helper functions for JSON serialization of enum
  static String _categorizationStatusToJson(String statusValue) => statusValue;
  static String _categorizationStatusFromJson(String? value) =>
      value ?? CategorizationStatus.uncategorized.value;

  IncomeModel({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.categoryId, // Added
    this.categorizationStatusValue = 'uncategorized', // Added with default
    required this.accountId,
    this.notes,
    this.confidenceScoreValue, // Added
    this.isRecurring = false,
    this.merchantId, // Added
    this.deletedAt,
  });

  factory IncomeModel.fromEntity(Income entity) {
    return IncomeModel(
      id: entity.id,
      title: entity.title,
      amount: entity.amount,
      date: entity.date,
      categoryId:
          entity.category?.id, // Get ID from Category entity if available
      categorizationStatusValue: entity.status.value, // Get string value
      accountId: entity.accountId,
      notes: entity.notes,
      confidenceScoreValue: entity.confidenceScore,
      isRecurring: entity.isRecurring,
      merchantId: entity.merchantId,
      deletedAt: entity.deletedAt,
    );
  }

  // toEntity now requires Category to be looked up elsewhere based on categoryId
  /// A copy in another category. Everything else is kept.
  IncomeModel withCategory(
    String? categoryId,
    CategorizationStatus status, [
    double? confidenceScore,
  ]) => _copy(
    categoryId: categoryId,
    categorizationStatusValue: status.value,
    confidenceScoreValue: confidenceScore,
    deletedAt: deletedAt,
  );

  /// A copy that is in the trash since [deletedAt], or back out of it if null.
  IncomeModel withDeletedAt(DateTime? deletedAt) => _copy(
    categoryId: categoryId,
    categorizationStatusValue: categorizationStatusValue,
    confidenceScoreValue: confidenceScoreValue,
    deletedAt: deletedAt,
  );

  IncomeModel _copy({
    required String? categoryId,
    required String categorizationStatusValue,
    required double? confidenceScoreValue,
    required DateTime? deletedAt,
  }) => IncomeModel(
    id: id,
    title: title,
    amount: amount,
    date: date,
    accountId: accountId,
    notes: notes,
    isRecurring: isRecurring,
    merchantId: merchantId,
    categoryId: categoryId,
    categorizationStatusValue: categorizationStatusValue,
    confidenceScoreValue: confidenceScoreValue,
    deletedAt: deletedAt,
  );

  Income toEntity() {
    return Income(
      id: id,
      title: title,
      amount: amount,
      date: date,
      // Category object is NOT constructed here anymore.
      category: null, // Set to null initially
      accountId: accountId,
      notes: notes,
      status: CategorizationStatusExtension.fromValue(
        categorizationStatusValue,
      ), // Convert string back to enum
      confidenceScore: confidenceScoreValue,
      isRecurring: isRecurring,
      merchantId: merchantId,
      deletedAt: deletedAt,
    );
  }

  factory IncomeModel.fromJson(Map<String, dynamic> json) =>
      _$IncomeModelFromJson(json);

  Map<String, dynamic> toJson() => _$IncomeModelToJson(this);
}
