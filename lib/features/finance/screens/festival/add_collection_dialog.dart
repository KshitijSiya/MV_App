// lib/features/finance/screens/festival/add_collection_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/date_picker_field.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

final FinanceService _financeService = FinanceService();

/// "Add Fund / Refund": a collection (positive) or refund (negative) with
/// its date (D9). [currentCashBalance] feeds the refund autofill button.
void showAddCollectionDialog(
  BuildContext context, {
  required FestivalModel festival,
  required int currentCashBalance,
}) {
  final TextEditingController amountController = TextEditingController();
  final TextEditingController receivedFromController = TextEditingController();
  final TextEditingController handledByController = TextEditingController();
  bool isRefund = false;
  bool isLoading = false;
  // The date the money actually changed hands (D9): default today, no future.
  DateTime dateReceived = DateTime.now();
  String? amountError;
  String? nameError;

  showDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(isRefund ? 'Refund' : 'Add Fund Contribution'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amountController,
                    onChanged: (_) {
                      if (amountError != null) setDialogState(() => amountError = null);
                    },
                    decoration: InputDecoration(
                      labelText: isRefund ? 'Refund Amount (₹)' : 'Amount (₹)',
                      errorText: amountError,
                      suffixIcon: isRefund && currentCashBalance > 0
                          ? IconButton(
                              icon: const Icon(Icons.bolt, color: Colors.amber),
                              tooltip: 'Autofill remaining balance',
                              onPressed: () {
                                amountController.text = currentCashBalance.toString();
                                setDialogState(() => amountError = null);
                              },
                            )
                          : null,
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(AppLimits.maxAmountDigits),
                    ],
                    autofocus: true,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    title: const Text('Is Refund?'),
                    value: isRefund,
                    onChanged: (val) {
                      setDialogState(() {
                        isRefund = val;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: receivedFromController,
                    onChanged: (_) {
                      if (nameError != null) setDialogState(() => nameError = null);
                    },
                    decoration: InputDecoration(
                      labelText: isRefund ? 'Refunded To' : 'Received From',
                      errorText: nameError,
                    ),
                    inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: handledByController,
                    decoration: const InputDecoration(labelText: 'Handled By'),
                    inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                  ),
                  const SizedBox(height: 12),
                  DatePickerField(
                    label: isRefund ? 'Date Refunded' : 'Date Received',
                    initialDate: dateReceived,
                    enabled: !isLoading,
                    onChanged: (picked) => setDialogState(() => dateReceived = picked),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        // Inline messages for empty fields (CONVENTIONS §2).
                        final rawAmount = int.tryParse(amountController.text) ?? 0;
                        final hasName = receivedFromController.text.trim().isNotEmpty;
                        if (rawAmount <= 0 || !hasName) {
                          setDialogState(() {
                            amountError = rawAmount <= 0 ? 'Enter an amount' : null;
                            nameError = hasName
                                ? null
                                : (isRefund ? 'Enter who it was refunded to' : 'Enter who it was received from');
                          });
                          return;
                        }

                        final user = context.read<CurrentUserProvider>();
                        final uid = user.uid;
                        if (uid == null) return;

                        setDialogState(() {
                          isLoading = true;
                        });

                        bool ok = false;
                        try {
                          final finalAmount = isRefund ? -rawAmount : rawAmount;
                          final newFund = FestivalFundModel(
                            id: '',
                            festivalId: festival.id,
                            amount: finalAmount,
                            dateReceived: dateReceived,
                            year: festival.year,
                            createdBy: uid,
                            createdAt: DateTime.now(),
                            updatedAt: DateTime.now(),
                            receivedFrom: receivedFromController.text.trim(),
                            handledBy: handledByController.text.trim(),
                          );

                          ok = await runSafeSave(
                            context,
                            () => _financeService.addFestivalFund(
                              festivalId: festival.id,
                              fund: newFund,
                              username: user.username,
                            ),
                          );
                        } finally {
                          // The spinner always stops (CONVENTIONS §2).
                          if (ctx.mounted) {
                            setDialogState(() {
                              isLoading = false;
                            });
                          }
                        }

                        if (ok && ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                      },
                child: isLoading
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Add'),
              ),
            ],
          );
        },
      );
    },
  );
}
