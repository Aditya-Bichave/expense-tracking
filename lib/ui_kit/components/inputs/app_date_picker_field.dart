import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'app_text_field.dart';

class AppDatePickerField extends StatefulWidget {
  final DateTime? selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final String label;
  final String? hint;

  const AppDatePickerField({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    this.label = 'Date',
    this.hint,
  });

  @override
  State<AppDatePickerField> createState() => _AppDatePickerFieldState();
}

class _AppDatePickerFieldState extends State<AppDatePickerField> {
  late final TextEditingController _controller;

  String get _text => widget.selectedDate == null
      ? ''
      : DateFormat.yMMMd().format(widget.selectedDate!);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _text);
  }

  @override
  void didUpdateWidget(AppDatePickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate == widget.selectedDate) return;
    // The text field is a descendant that is already built, so it cannot be
    // notified during this build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.text = _text;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted) return;
    if (picked != null && picked != widget.selectedDate) {
      widget.onDateSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: widget.label,
      hint: widget.hint,
      controller: _controller,
      readOnly: true,
      onTap: _selectDate,
      suffixIcon: const Icon(Icons.calendar_today),
    );
  }
}
