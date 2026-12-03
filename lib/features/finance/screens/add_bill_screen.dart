// lib/features/finance/screens/add_bill_screen.dart
// --- WEB-COMPATIBLE + CLOUDINARY INTEGRATION ---

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/date_picker_field.dart';
import 'package:mv_app/core/widgets/receipt_image_picker.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';

class AddBillScreen extends StatefulWidget {
  final FestivalModel festival;

  const AddBillScreen({super.key, required this.festival});

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _paidByController = TextEditingController();
  bool _isReimbursement = false;
  DateTime _selectedDate = DateTime.now();

  // ADDED: Instance of StorageService
  final StorageService _storageService = StorageService();
  
  PickedPhoto? _pickedImage; // Already compressed and size-checked
  bool _isLoading = false;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    _paidByController.dispose();
    super.dispose();
  }

  // --- Save (photo first, then Firestore) ---
  Future<void> _saveBill() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final int currentYear = widget.festival.year;
    final String currentFestivalId = widget.festival.id;
    final user = context.read<CurrentUserProvider>();
    final uid = user.uid;

    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be logged in to save a bill.')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    bool ok = false;
    try {
      // 1. Photo first, as its own step (CONVENTIONS §1)
      String? imageUrl;
      if (_pickedImage != null) {
        final String billImageId = '${DateTime.now().millisecondsSinceEpoch}_$uid';
        imageUrl = await runSafeUpload(
          context,
          () => _storageService.uploadReceiptImage(_pickedImage!.file, billImageId),
        );
        if (imageUrl == null || !mounted) return;
      }

      // 2. Then the Firestore save
      ok = await runSafeSave(
        context,
        () async {
          // Firestore generates the ID
          final newBill = FestivalBillModel(
            id: '',
            festivalId: currentFestivalId,
            title: _titleController.text,
            totalAmount: int.parse(_amountController.text),
            description: _descriptionController.text,
            receiptDate: _selectedDate,
            year: currentYear,
            createdBy: uid,
            isDeleted: false,
            receiptUrl: imageUrl,
            storagePath: null,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            lastEditedBy: null,
            paidBy: _paidByController.text.isEmpty ? null : _paidByController.text,
            isReimbursement: _isReimbursement,
          );

          // FinanceService handles ID sync + audit log
          await FinanceService().addFestivalBill(
            festivalId: currentFestivalId,
            bill: newBill,
            username: user.username,
          );
        },
        successMessage: 'Bill saved successfully!',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }

    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add New Bill'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: ListView(
                  children: [
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(labelText: 'Title'),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a title';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [AmountInputFormatter()],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an amount';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter valid digits only';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),
                    // 1. Payment Status Switch
                    SwitchListTile(
                      title: Text(
                        _isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund',
                        style: TextStyle(
                          color: _isReimbursement ? Colors.red : Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      value: _isReimbursement,
                      onChanged: (val) {
                        setState(() {
                          _isReimbursement = val;
                        });
                      },
                    ),
                    
                    // 2. Paid By Field (Optional)
                    TextFormField(
                      controller: _paidByController,
                      decoration: const InputDecoration(
                        labelText: 'Paid By (Optional)',
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                    ),

                    TextFormField(
                      controller: _descriptionController,
                      decoration:
                          const InputDecoration(labelText: 'Description (Optional)'),
                      maxLines: 3,
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxDescriptionLength)],
                    ),
                    const SizedBox(height: 16),
                    DatePickerField(
                      label: 'Receipt Date',
                      initialDate: _selectedDate,
                      onChanged: (date) => setState(() => _selectedDate = date),
                    ),
                    const SizedBox(height: 16),

                    // Photo: picked, compressed and checked for 2 MB straight away
                    ReceiptImagePicker(
                      photo: _pickedImage,
                      onPicked: (photo) => setState(() => _pickedImage = photo),
                      onRemoved: () => setState(() => _pickedImage = null),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _saveBill,
                      child: const Text('Save Bill'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}