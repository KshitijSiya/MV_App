// lib/features/finance/screens/dashboard/clone_festivals_dialog.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

final FinanceService _financeService = FinanceService();

/// Copies festivals (name + icon only, D18) from another year into
/// [selectedYear], skipping names that already exist (Admin).
void showCloneFestivalsDialog(
  BuildContext context, {
  required List<FestivalModel> currentFestivals,
  required int selectedYear,
  required List<int> availableYears,
}) {
  int sourceYear = selectedYear - 1;
  if (!availableYears.contains(sourceYear)) {
    sourceYear = availableYears.firstWhere((y) => y != selectedYear, orElse: () => selectedYear - 1);
  }

  showDialog(
    context: context,
    builder: (ctx) {
      final List<FestivalModel> previousFestivals = [];
      final List<FestivalModel> selectedToClone = [];
      bool isLoadingFestivals = true;
      bool isCloning = false;
      bool isInitialized = false;

      // Load initially
      void loadSourceFestivals(int year, StateSetter setDialogState) async {
        setDialogState(() {
          isLoadingFestivals = true;
          previousFestivals.clear();
          selectedToClone.clear();
        });
        final list = await _financeService.getFestivalsStream(year).first;
        setDialogState(() {
          isLoadingFestivals = false;
          previousFestivals.addAll(list);
          selectedToClone.addAll(list); // Check all by default
        });
      }

      return StatefulBuilder(
        builder: (context, setDialogState) {
          // Trigger load once on build safely using the isInitialized flag
          if (!isInitialized) {
            isInitialized = true;
            Future.microtask(() => loadSourceFestivals(sourceYear, setDialogState));
          }

          return AlertDialog(
            title: const Text('Clone Festivals'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Source Year: '),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        value: sourceYear,
                        items: availableYears.where((y) => y != selectedYear).map((y) {
                          return DropdownMenuItem<int>(
                            value: y,
                            child: Text(y.toString()),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              sourceYear = val;
                            });
                            loadSourceFestivals(sourceYear, setDialogState);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Select festivals to clone:'),
                  const SizedBox(height: 8),
                  Expanded(
                    child: isLoadingFestivals
                        ? const Center(child: CircularProgressIndicator())
                        : previousFestivals.isEmpty
                            ? const Center(child: Text('No festivals found in this year.'))
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: previousFestivals.length,
                                itemBuilder: (context, index) {
                                  final fest = previousFestivals[index];
                                  final isSelected = selectedToClone.contains(fest);
                                  return CheckboxListTile(
                                    title: Text(fest.name),
                                    value: isSelected,
                                    onChanged: (val) {
                                      setDialogState(() {
                                        if (val == true) {
                                          selectedToClone.add(fest);
                                        } else {
                                          selectedToClone.remove(fest);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isCloning ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: (isCloning || isLoadingFestivals || selectedToClone.isEmpty)
                    ? null
                    : () async {
                        final uid = context.read<CurrentUserProvider>().uid;
                        if (uid == null) return;

                        // Skip any name that already exists this year (or twice in
                        // the selection), case-insensitive.
                        final existing = currentFestivals.map((f) => f.name.toLowerCase()).toSet();
                        final toClone = <FestivalModel>[];
                        for (final oldFest in selectedToClone) {
                          if (existing.add(oldFest.name.toLowerCase())) toClone.add(oldFest);
                        }
                        final skipped = selectedToClone.length - toClone.length;

                        if (toClone.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(skipped == 1
                                ? 'Nothing cloned: that festival already exists in $selectedYear.'
                                : 'Nothing cloned: all $skipped festivals already exist in $selectedYear.'),
                          ));
                          return;
                        }

                        setDialogState(() {
                          isCloning = true;
                        });

                        final cloned = toClone.length;
                        final summary = StringBuffer(
                            'Cloned $cloned ${cloned == 1 ? 'festival' : 'festivals'}');
                        if (skipped > 0) {
                          summary.write(', skipped $skipped that already ${skipped == 1 ? 'exists' : 'exist'}');
                        }
                        summary.write('.');

                        bool ok = false;
                        try {
                          ok = await runSafeSave(
                            context,
                            () => _financeService.cloneFestivals(
                              sources: toClone,
                              year: selectedYear,
                              createdBy: uid,
                            ),
                            successMessage: summary.toString(),
                          );
                        } finally {
                          if (ctx.mounted) setDialogState(() => isCloning = false);
                        }

                        if (ok && ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                      },
                child: isCloning
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Clone Selected'),
              ),
            ],
          );
        },
      );
    },
  );
}
