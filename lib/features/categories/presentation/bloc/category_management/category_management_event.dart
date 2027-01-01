part of 'category_management_bloc.dart';

abstract class CategoryManagementEvent extends Equatable {
  const CategoryManagementEvent();
  @override
  List<Object?> get props => [];
}

class LoadCategories extends CategoryManagementEvent {
  const LoadCategories({this.forceReload = false});
  final bool forceReload;
  @override
  List<Object> get props => [forceReload];
}

class AddCategory extends CategoryManagementEvent {
  /// Set if something already refers to the new category, such as the
  /// transaction it was made for.
  final String? id;
  final String name;
  final String iconName;
  final String colorHex;
  final CategoryType type;
  final String? parentId;

  const AddCategory({
    this.id,
    required this.name,
    required this.iconName,
    required this.colorHex,
    required this.type,
    this.parentId,
  });
  @override
  List<Object?> get props => [id, name, iconName, colorHex, type, parentId];
}

class UpdateCategory extends CategoryManagementEvent {
  final Category category; // Pass the full updated entity
  const UpdateCategory({required this.category});
  @override
  List<Object> get props => [category];
}

class DeleteCategory extends CategoryManagementEvent {
  final String categoryId;
  const DeleteCategory({required this.categoryId});
  @override
  List<Object> get props => [categoryId];
}

// Optional: Event to clear messages
class ClearCategoryMessages extends CategoryManagementEvent {
  const ClearCategoryMessages();
}
