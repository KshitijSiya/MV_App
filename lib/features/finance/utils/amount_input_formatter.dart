// lib/features/finance/utils/amount_input_formatter.dart

import 'package:flutter/services.dart';
import 'package:mv_app/core/constants/app_limits.dart';

/// Formatter that restricts amount input to:
/// - Max 7 digits (₹9,999,999 limit)
/// - Digits only (no letters, no decimals)
/// - Used for all amount TextFields in Finance module
class AmountInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow only digits
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Filter: keep only digits
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    // Limit to AppLimits.maxAmountDigits (7) digits
    if (digitsOnly.length > AppLimits.maxAmountDigits) {
      return oldValue; // Reject if too many digits
    }

    return TextEditingValue(
      text: digitsOnly,
      selection: TextSelection.collapsed(offset: digitsOnly.length),
    );
  }
}

/// Helper function to format int amount to Indian currency format
/// Example: 1234567 → "₹12,34,567"
String formatAmountInIndian(int amount) {
  final str = amount.toString();
  
  if (str.length <= 3) {
    return '₹$str';
  }

  // Build from right to left: last 3, then groups of 2
  final reversed = str.split('').reversed.toList();
  final parts = <String>[];

  // First part: last 3 digits
  parts.add(reversed.sublist(0, 3).reversed.join());

  // Remaining: groups of 2
  for (int i = 3; i < reversed.length; i += 2) {
    final end = (i + 2 <= reversed.length) ? i + 2 : reversed.length;
    final part = reversed.sublist(i, end).reversed.join();
    parts.add(part);
  }

  // Reverse parts and join with comma
  return '₹${parts.reversed.join(',')}';
}
