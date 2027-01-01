// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal_contribution_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class GoalContributionModelAdapter extends TypeAdapter<GoalContributionModel> {
  @override
  final typeId = 7;

  @override
  GoalContributionModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return GoalContributionModel(
      id: fields[0] as String,
      goalId: fields[1] as String,
      amount: (fields[2] as num).toDouble(),
      date: fields[3] as DateTime,
      note: fields[4] as String?,
      createdAt: fields[5] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, GoalContributionModel obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.goalId)
      ..writeByte(2)
      ..write(obj.amount)
      ..writeByte(3)
      ..write(obj.date)
      ..writeByte(4)
      ..write(obj.note)
      ..writeByte(5)
      ..write(obj.createdAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GoalContributionModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GoalContributionModel _$GoalContributionModelFromJson(
  Map<String, dynamic> json,
) => GoalContributionModel(
  id: json['id'] as String,
  goalId: json['goalId'] as String,
  amount: (json['amount'] as num).toDouble(),
  date: DateTime.parse(json['date'] as String),
  note: json['note'] as String?,
  createdAt: DateTime.parse(json['createdAt'] as String),
);

Map<String, dynamic> _$GoalContributionModelToJson(
  GoalContributionModel instance,
) => <String, dynamic>{
  'id': instance.id,
  'goalId': instance.goalId,
  'amount': instance.amount,
  'date': instance.date.toIso8601String(),
  'note': instance.note,
  'createdAt': instance.createdAt.toIso8601String(),
};
