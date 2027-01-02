import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
// Keep if needed elsewhere
import 'package:expense_tracker/core/widgets/common_form_fields.dart'; // Import common builders
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/entities/category_type.dart';
import 'package:expense_tracker/features/categories/presentation/bloc/category_management/category_management_bloc.dart';
import 'package:expense_tracker/features/categories/presentation/widgets/category_appearance_form_section.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
// Keep for section if needed
import 'package:expense_tracker/core/utils/color_utils.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:uuid/uuid.dart';
import 'package:expense_tracker/ui_bridge/bridge_list_tile.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

// Keep for common builder

class AddEditCategoryScreen extends StatelessWidget {
  final Category? initialCategory;
  final CategoryType? initialType; // Added to receive initial type

  const AddEditCategoryScreen({
    super.key,
    this.initialCategory,
    this.initialType, // Added
  });

  @override
  Widget build(BuildContext context) {
    final bool isEditing = initialCategory != null;
    // Get forced initial type from arguments if passed via push extra
    final routeArgs =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final forcedInitialType = routeArgs?['initialType'] as CategoryType?;

    log.info(
      "[AddEditCategoryScreen] Building. Editing: $isEditing. Category: ${initialCategory?.name}. Forced Initial Type: ${forcedInitialType?.name}",
    );

    return BridgeScaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Category' : 'Add Category'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        // Ensure CategoryManagementBloc is provided up the tree or provide here
        child: CategoryForm(
          initialCategory: initialCategory,
          initialType:
              forcedInitialType ?? initialType ?? initialCategory?.type,
          onSubmit:
              (name, iconName, colorHex, type, parentId, categoryObject) async {
                log.info(
                  "[AddEditCategoryScreen] Form submitted. Name: $name, Type: ${type.name}",
                );
                final bloc = context.read<CategoryManagementBloc>();
                if (isEditing) {
                  bloc.add(UpdateCategory(category: categoryObject));
                } else {
                  bloc.add(
                    AddCategory(
                      id: categoryObject.id,
                      name: name,
                      iconName: iconName,
                      colorHex: colorHex,
                      type: type,
                      parentId: parentId,
                    ),
                  );
                }
                // A name that is taken, for one, is only refused now. Leaving
                // before would lose what was entered, and hand out a category
                // that does not exist.
                final result = await bloc.stream.firstWhere(
                  (state) =>
                      state.status == CategoryManagementStatus.loaded ||
                      state.status == CategoryManagementStatus.error,
                  orElse: () => bloc.state,
                );
                if (!context.mounted) return;
                if (result.status == CategoryManagementStatus.error) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(plainMessage(result.errorMessage)),
                      ),
                    );
                  return;
                }
                Navigator.of(context).pop(isEditing ? null : categoryObject);
              },
        ),
      ),
    );
  }
}

// --- Category Form Widget ---
class CategoryForm extends StatefulWidget {
  final Category? initialCategory;
  final CategoryType? initialType;
  final Function(
    String name,
    String iconName,
    String colorHex,
    CategoryType type,
    String? parentId,
    Category categoryObject,
  )
  onSubmit;

  const CategoryForm({
    super.key,
    this.initialCategory,
    this.initialType,
    required this.onSubmit,
  });

  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  String _selectedIconName = 'category';
  Color _selectedColor = Colors.blue;
  late CategoryType _selectedType;
  String? _selectedParentId;
  late bool _isTypeChangeAllowed;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCategory;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _selectedIconName = initial?.iconName ?? 'category';
    _selectedColor = initial != null
        ? ColorUtils.fromHex(initial.colorHex)
        : Colors.blue;
    _selectedType = widget.initialType ?? initial?.type ?? CategoryType.expense;
    _selectedParentId = initial?.parentCategoryId;
    _isTypeChangeAllowed =
        widget.initialCategory == null && widget.initialType == null;
    log.info(
      "[CategoryForm] initState. Initial Type: ${_selectedType.name}, AllowChange: $_isTypeChangeAllowed",
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submitForm() {
    if (_formKey.currentState!.validate()) {
      log.info(
        "[CategoryForm] Form validated. Submitting with Type: ${_selectedType.name}",
      );
      final categoryObject = Category(
        id: widget.initialCategory?.id ?? sl<Uuid>().v4(),
        name: _nameController.text.trim(),
        iconName: _selectedIconName,
        colorHex: ColorUtils.toHex(_selectedColor),
        type: _selectedType,
        isCustom: true,
        parentCategoryId: _selectedParentId,
      );
      widget.onSubmit(
        categoryObject.name,
        categoryObject.iconName,
        categoryObject.colorHex,
        categoryObject.type,
        categoryObject.parentCategoryId,
        categoryObject,
      );
    } else {
      log.warning("[CategoryForm] Form validation failed.");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please correct the errors in the form.'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
    }
  }

  /// Categories eligible as a parent for the one being edited.
  ///
  /// Restricted to top-level categories of the same type. Allowing a
  /// subcategory to be a parent would permit arbitrary nesting, and with it
  /// cycles (A parent of B, B parent of A) that nothing downstream is written to
  /// survive. One level is what the UI shows and what the pickers assume.
  List<Category> _eligibleParents(CategoryManagementState state) {
    final sameType = _selectedType == CategoryType.expense
        ? state.allExpenseCategories
        : state.allIncomeCategories;
    final editingId = widget.initialCategory?.id;

    return sameType
        .where((c) => c.parentCategoryId == null && c.id != editingId)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Category? _parentById(String? id) {
    if (id == null) return null;
    final state = context.read<CategoryManagementBloc>().state;
    final all = [...state.allExpenseCategories, ...state.allIncomeCategories];
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> _showParentPicker() async {
    final state = context.read<CategoryManagementBloc>().state;
    final candidates = _eligibleParents(state);

    final selectedId = await showModalBottomSheet<String?>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _ParentCategorySheet(
        candidates: candidates,
        selectedId: _selectedParentId,
      ),
    );

    // Dismissing the sheet yields null, which must not be confused with picking
    // "None" -- that returns a sentinel, so clearing the parent stays explicit.
    if (selectedId == null || !mounted) return;
    setState(() {
      _selectedParentId = selectedId == _ParentCategorySheet.noneSentinel
          ? null
          : selectedId;
    });
  }

  // Removed _getPrefixIcon

  @override
  Widget build(BuildContext context) {
    final modeTheme = context.modeTheme;
    final theme = Theme.of(context);
    final bool isEditing = widget.initialCategory != null;

    final List<Color> expenseColors = [
      theme.colorScheme.errorContainer.withValues(alpha: 0.7),
      theme.colorScheme.errorContainer,
    ];
    final List<Color> incomeColors = [
      theme.colorScheme.primaryContainer,
      theme.colorScheme.primaryContainer.withValues(alpha: 0.7),
    ];

    return Form(
      key: _formKey,
      child: ListView(
        padding:
            modeTheme?.pagePadding.copyWith(
              left: 16,
              right: 16,
              bottom: 40,
              top: 16,
            ) ??
            context.space.allLg.copyWith(bottom: 40),
        children: [
          // Category Type Toggle
          CommonFormFields.buildTypeToggle(
            context: context,
            initialIndex: _selectedType == CategoryType.expense ? 0 : 1,
            labels: const ['Expense', 'Income'],
            activeBgColors: [expenseColors, incomeColors], // Pass list of lists
            disabled: !_isTypeChangeAllowed,
            onToggle: (index) {
              if (index != null) {
                final newType = index == 0
                    ? CategoryType.expense
                    : CategoryType.income;
                if (_selectedType != newType) {
                  setState(() => _selectedType = newType);
                  log.info(
                    "[CategoryForm] Type toggled to: ${_selectedType.name}",
                  );
                  // Reset parent on type change
                  // setState(() => _selectedParentId = null);
                }
              }
            },
          ),
          const SizedBox(height: 16),

          // Category Name
          CommonFormFields.buildNameField(
            context: context,
            controller: _nameController,
            labelText: 'Category Name',
            iconKey: 'label',
            fallbackIcon: Icons.label_outline,
          ),
          const SizedBox(height: 20),

          // Parent Category Picker
          BridgeListTile(
            leading: CommonFormFields.getPrefixIcon(
              context,
              'parent',
              Icons.account_tree_outlined,
            ), // Use public helper
            title: const Text("Parent Category"),
            // Show the parent's name; the raw id is meaningless to the user, and
            // a dangling id reads as "None" rather than as a uuid.
            subtitle: Text(
              _parentById(_selectedParentId)?.name ?? "None (Top Level)",
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _showParentPicker,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: theme.dividerColor),
              borderRadius: context.kit.radii.small,
            ),
            tileColor: theme.colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(height: 20),

          // Appearance Section
          CategoryAppearanceFormSection(
            selectedIconName: _selectedIconName,
            selectedColor: _selectedColor,
            onIconSelected: (newIcon) =>
                setState(() => _selectedIconName = newIcon),
            onColorSelected: (newColor) =>
                setState(() => _selectedColor = newColor),
          ),
          const SizedBox(height: 40),

          // Submit Button
          ElevatedButton.icon(
            key: const ValueKey('button_submit'),
            icon: Icon(
              isEditing ? Icons.save_outlined : Icons.add_circle_outline,
            ),
            label: Text(isEditing ? 'Update Category' : 'Add Category'),
            style: ElevatedButton.styleFrom(
              padding: context.space.vLg,
              textStyle: theme.textTheme.titleMedium,
            ),
            onPressed: _submitForm,
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet listing the categories that may act as a parent.
///
/// Returns the chosen category's id, [noneSentinel] to clear the parent, or null
/// if dismissed.
class _ParentCategorySheet extends StatelessWidget {
  const _ParentCategorySheet({
    required this.candidates,
    required this.selectedId,
  });

  /// Distinguishes "the user chose None" from "the user dismissed the sheet",
  /// both of which would otherwise arrive as null.
  static const String noneSentinel = '__none__';

  final List<Category> candidates;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              'Parent Category',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: RadioGroup<String>(
              groupValue: selectedId ?? noneSentinel,
              onChanged: (v) => Navigator.of(context).pop(v),
              child: ListView(
                shrinkWrap: true,
                children: [
                  RadioListTile<String>(
                    value: noneSentinel,
                    title: const Text('None (Top Level)'),
                  ),
                  if (candidates.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No other top-level categories of this type yet. Create '
                        'one first to nest this category under it.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    for (final category in candidates)
                      RadioListTile<String>(
                        value: category.id,
                        title: Text(category.name),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
