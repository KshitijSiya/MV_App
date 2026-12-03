// lib/features/finance/screens/edit_bill_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/date_picker_field.dart';
import 'package:mv_app/core/widgets/receipt_image_picker.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';

class EditBillScreen extends StatefulWidget {
  final FestivalBillModel festivalBill;

  const EditBillScreen({
    super.key,
    required this.festivalBill,
  });

  @override
  State<EditBillScreen> createState() => _EditBillScreenState();
}

class _EditBillScreenState extends State<EditBillScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _amountController;
  late TextEditingController _descriptionController;
  late TextEditingController _paidByController;
  late bool _isReimbursement;
  late DateTime _selectedDate;

  final StorageService _storageService = StorageService();

  PickedPhoto? _newImage;
  String? _existingImageUrl;
  bool _isLoading = false;
  bool _isDeletingImage = false;

  @override
  void initState() {
    super.initState();
    _checkEditPermission();
    
    _titleController = TextEditingController(text: widget.festivalBill.title);
    _amountController = TextEditingController(text: widget.festivalBill.totalAmount.toString());
    _descriptionController = TextEditingController(text: widget.festivalBill.description);
    _paidByController = TextEditingController(text: widget.festivalBill.paidBy ?? '');
    _isReimbursement = widget.festivalBill.isReimbursement;
    _selectedDate = widget.festivalBill.receiptDate;
    _existingImageUrl = widget.festivalBill.receiptUrl;
  }

  void _checkEditPermission() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = context.read<CurrentUserProvider>();
      if (user.uid == null) {
        Navigator.of(context).pop();
        return;
      }

      final canEdit = PermissionService.canEditBill(
        bill: widget.festivalBill,
        currentUserUid: user.uidOrEmpty,
        currentUserRole: user.role,
      );

      if (!canEdit) {
        if (mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Edit permission denied.'),
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    _paidByController.dispose();
    super.dispose();
  }

  void _removeExistingImage() {
    setState(() {
      _newImage = null;
      _existingImageUrl = null;
      _isDeletingImage = true;
    });
  }

  Future<void> _saveBill() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final user = context.read<CurrentUserProvider>();
    final uid = user.uid;

    if (uid == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not logged in')),
        );
      }
      return;
    }
    
    final canEdit = PermissionService.canEditBill(
      bill: widget.festivalBill,
      currentUserUid: uid,
      currentUserRole: user.role,
    );

    if (!canEdit) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Edit window closed')),
        );
      }
      return;
    }

    setState(() {
      _isLoading = true;
    });

    bool ok = false;
    try {
      String? imageUrl = widget.festivalBill.receiptUrl;
      String? storagePath = widget.festivalBill.storagePath;

      // 1. New photo first, as its own step (CONVENTIONS §1)
      if (_newImage != null) {
        final String billImageId = '${DateTime.now().millisecondsSinceEpoch}_${widget.festivalBill.id}';
        imageUrl = await runSafeUpload(
          context,
          () => _storageService.uploadReceiptImage(_newImage!.file, billImageId),
        );
        if (imageUrl == null || !mounted) return;
        storagePath = null;
      } else if (_isDeletingImage) {
        imageUrl = null;
        storagePath = null;
      }

      // 2. Then the Firestore save
      ok = await runSafeSave(
        context,
        () async {

          final updatedBill = FestivalBillModel(
            id: widget.festivalBill.id,
            festivalId: widget.festivalBill.festivalId,
            title: _titleController.text,
            totalAmount: int.parse(_amountController.text),
            description: _descriptionController.text,
            receiptDate: _selectedDate,
            year: widget.festivalBill.year,
            createdBy: widget.festivalBill.createdBy,
            isDeleted: widget.festivalBill.isDeleted,
            createdAt: widget.festivalBill.createdAt,
            updatedAt: DateTime.now(),
            lastEditedBy: uid,
            receiptUrl: imageUrl,
            storagePath: storagePath,
            paidBy: _paidByController.text.isEmpty ? null : _paidByController.text,
            isReimbursement: _isReimbursement,
          );

          await FinanceService().updateFestivalBill(
            festivalId: widget.festivalBill.festivalId,
            bill: updatedBill,
            editedBy: uid,
            editedByUsername: user.username,
          );
        },
        successMessage: 'Bill updated successfully!',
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
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Bill'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        border: OutlineInputBorder(),
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a title';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(
                        labelText: 'Amount (₹)',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [AmountInputFormatter()],
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter an amount';
                        }
                        final amount = int.tryParse(value);
                        if (amount == null || amount <= 0) {
                          return 'Please enter a valid amount';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _descriptionController,
                      decoration: const InputDecoration(
                        labelText: 'Description (Optional)',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 3,
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxDescriptionLength)],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _paidByController,
                      decoration: const InputDecoration(
                        labelText: 'Paid By (Optional)',
                        hintText: 'e.g. Society Treasurer, Member Name',
                        border: OutlineInputBorder(),
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                    ),
                    const SizedBox(height: 16),
                    DatePickerField(
                      label: 'Receipt Date',
                      initialDate: _selectedDate,
                      onChanged: (date) => setState(() => _selectedDate = date),
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      title: const Text('Reimbursement Pending'),
                      subtitle: const Text('Check this if this was paid out-of-pocket by a member'),
                      value: _isReimbursement,
                      onChanged: (val) {
                        setState(() {
                          _isReimbursement = val;
                        });
                      },
                    ),
                    const SizedBox(height: 24),
                    // Photo: picked, compressed and checked for 2 MB straight away
                    ReceiptImagePicker(
                      photo: _newImage,
                      existingUrl: _existingImageUrl ?? (_isDeletingImage ? null : widget.festivalBill.imageUrl),
                      showEmptyPlaceholder: true,
                      pickLabel: 'Add Receipt Image',
                      changeLabel: 'Change Receipt Image',
                      onPicked: (photo) => setState(() {
                        _newImage = photo;
                        _isDeletingImage = false;
                      }),
                      onRemoved: _removeExistingImage,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _saveBill,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text('Save Changes'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}