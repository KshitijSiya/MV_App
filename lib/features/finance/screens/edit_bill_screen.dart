// lib/features/finance/screens/edit_bill_screen.dart
// --- NEW, FULLY UPDATED FILE ---

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';

class EditBillScreen extends StatefulWidget {
  final BillModel bill;
  final String categoryId; // --- CHANGED: Now accepts categoryId ---

  const EditBillScreen({
    super.key,
    required this.bill,
    required this.categoryId, // --- CHANGED ---
  });

  @override
  State<EditBillScreen> createState() => _EditBillScreenState();
}

class _EditBillScreenState extends State<EditBillScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _amountController;
  late TextEditingController _descriptionController;
  late DateTime _selectedDate;

  final FinanceService _financeService = FinanceService();
  final StorageService _storageService = StorageService();

  XFile? _pickedImage;
  String? _existingImageUrl;
  bool _isLoading = false;
  bool _isDeletingImage = false; // To track image removal

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.bill.title);
    _amountController =
        TextEditingController(text: widget.bill.totalAmount.toString());
    _descriptionController =
        TextEditingController(text: widget.bill.description);
    _selectedDate = widget.bill.receiptDate;
    _existingImageUrl = widget.bill.imageUrl;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(widget.bill.year, 1, 1),
      lastDate: DateTime(widget.bill.year, 12, 31),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickImage() async {
    final XFile? file = await _storageService.pickImage();
    if (file != null) {
      setState(() {
        _pickedImage = file;
        _isDeletingImage = false; // A new image overrides removal
        _existingImageUrl = null; // New image replaces old one
      });
    }
  }

  void _removeImage() {
    setState(() {
      _pickedImage = null;
      _isDeletingImage = true; // Mark old image for deletion
      _existingImageUrl = null;
    });
  }

  Future<void> _saveBill() async {
    if (_isLoading) return;

    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      try {
        String? imageUrl = widget.bill.imageUrl; // Start with the original URL

        // 1. Handle image changes
        // Case A: User picked a new image
        if (_pickedImage != null) {
          // Delete the old image if it exists
          if (widget.bill.imageUrl != null) {
            await _storageService.deleteReceiptImage(widget.bill.imageUrl!);
          }
          // Upload the new one
          imageUrl = await _storageService.uploadReceiptImage(
            _pickedImage!,
            widget.bill.id,
          );
        }
        // Case B: User removed the existing image
        else if (_isDeletingImage && widget.bill.imageUrl != null) {
          await _storageService.deleteReceiptImage(widget.bill.imageUrl!);
          imageUrl = null;
        }
        // Case C: No image changes... imageUrl just stays as it was.

        // 2. Create the updated BillModel
        // We use copyWith (if you have it) or just build a new one
        final updatedBill = BillModel(
          id: widget.bill.id, // Keep the same ID
          title: _titleController.text,
          totalAmount: double.tryParse(_amountController.text) ?? 0.0,
          receiptDate: _selectedDate,
          description: _descriptionController.text,
          createdBy: widget.bill.createdBy, // Keep original creator
          imageUrl: imageUrl, // The new or existing URL
          isDeleted: widget.bill.isDeleted,
          year: widget.bill.year,
        );

        // 3. Save the bill to Firestore
        await _financeService.updateBill(
          categoryId: widget.categoryId, // --- FIXED ---
          bill: updatedBill,
        );

        // 4. Pop the screen
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bill updated successfully!')),
          );
          // Pop twice to get back to the bills list
          Navigator.of(context).pop(); // Pop edit screen
          Navigator.of(context)
              .pop(); // Pop details screen (to show the update)
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to update bill: $e')),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  // --- NEW: UI for showing the current/new image ---
  Widget _buildImagePreview() {
    // Case 1: A new image has been picked
    if (_pickedImage != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(_pickedImage!.path),
          height: 200,
          width: double.infinity,
          fit: BoxFit.cover,
        ),
      );
    }
    // Case 2: An existing image is still attached
    if (_existingImageUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          _existingImageUrl!,
          height: 200,
          width: double.infinity,
          fit: BoxFit.cover,
        ),
      );
    }
    // Case 3: No image
    return Container(
      height: 100,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Center(
        child: Text(
          'No receipt attached.',
          style: TextStyle(color: Colors.grey[600]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Bill'),
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Updating Bill...'),
                ],
              ),
            )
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
                        labelText: 'Title / Bill For',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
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
                        prefixText: '₹ ',
                      ),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an amount';
                        }
                        if (double.tryParse(value) == null) {
                          return 'Please enter a valid number';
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
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Date: ${DateFormat('dd/MM/yyyy').format(_selectedDate)}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.calendar_month),
                          onPressed: () => _selectDate(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Receipt',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // --- NEW: Image Preview Widget ---
                    _buildImagePreview(),
                    const SizedBox(height: 8),

                    // --- NEW: Image Button Row ---
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Change'),
                            onPressed: _pickImage,
                          ),
                        ),
                        if (_pickedImage != null || _existingImageUrl != null)
                          const SizedBox(width: 8),
                        if (_pickedImage != null || _existingImageUrl != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Remove'),
                              onPressed: _removeImage,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _saveBill,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      child: const Text('Update Bill'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}