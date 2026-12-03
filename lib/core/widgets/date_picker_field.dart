// lib/core/widgets/date_picker_field.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/core/constants/app_limits.dart';

/// A tappable field that shows a date and opens the date picker.
/// By default it allows dates from [AppLimits.firstYear] up to today:
/// no future dates (CONVENTIONS §6).
class DatePickerField extends StatelessWidget {
  const DatePickerField({
    super.key,
    required this.initialDate,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.label = 'Date',
    this.enabled = true,
  });

  final DateTime initialDate;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String label;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var first = firstDate ?? DateTime(AppLimits.firstYear);
    var last = lastDate ?? today;
    // Never let an older or odd stored date crash the picker.
    if (initialDate.isBefore(first)) first = initialDate;
    if (initialDate.isAfter(last)) last = initialDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null && picked != initialDate) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? () => _pick(context) : null,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today),
          enabled: enabled,
        ),
        child: Text(DateFormat.yMMMd().format(initialDate)),
      ),
    );
  }
}
