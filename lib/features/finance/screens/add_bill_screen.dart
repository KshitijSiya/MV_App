// lib/features/finance/screens/add_bill_screen.dart
// --- WEB-COMPATIBLE + CLOUDINARY INTEGRATION ---

import 'package:flutter/foundation.dart'; // For kIsWeb & Uint8List
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
// REMOVED: import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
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
  
  XFile? _pickedImage; // Web-safe file type
  bool _isLoading = false;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // --- 1. WEB-SAFE PICKER ---
  Future<void> _pickImage(ImageSource source) async {
    final ImagePicker picker = ImagePicker();
    try {
      final XFile? image = await picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      
      if (image == null) return;

      // Size check (5MB)
      final int fileSize = await image.length();
      if (fileSize > 5 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
             content: Text('Image is too large. Please pick a file under 5MB.'),
             backgroundColor: Colors.red,
          )
        );
        return;
      }

      setState(() {
        _pickedImage = image;
      });
    } catch (e) {
      print('Error picking image: $e');
    }
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt),
            title: const Text('Take Photo'),
            onTap: () {
              Navigator.of(ctx).pop();
              _pickImage(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.image),
            title: const Text('Choose from Gallery'),
            onTap: () {
              Navigator.of(ctx).pop();
              _pickImage(ImageSource.gallery);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _presentDatePicker() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  // --- 2. WEB-SAFE SAVE (Updated for Cloudinary) ---
  Future<void> _saveBill() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final int currentYear = widget.festival.year;
    final String currentFestivalId = widget.festival.id;
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be logged in to save a bill.')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      String? imageUrl;
      // Note: We don't use 'imagePath' for Cloudinary like we did for Firebase Storage

      if (_pickedImage != null) {
        // 1. Create unique ID for the image
        final String billImageId = '${DateTime.now().millisecondsSinceEpoch}_${currentUser.uid}';

        // 2. Upload using Cloudinary Service
        imageUrl = await _storageService.uploadReceiptImage(_pickedImage!, billImageId);
      }

      // 4. Create Bill Model (Firestore will generate ID)
      final newBill = FestivalBillModel(
        id: '',
        festivalId: currentFestivalId,
        title: _titleController.text,
        totalAmount: int.parse(_amountController.text),
        description: _descriptionController.text,
        receiptDate: _selectedDate,
        year: currentYear,
        createdBy: currentUser.uid,
        isDeleted: false,
        receiptUrl: imageUrl,
        storagePath: null,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        lastEditedBy: null,
        paidBy: _paidByController.text.isEmpty ? null : _paidByController.text,
        isReimbursement: _isReimbursement,
      );

      // 5. Save using FinanceService (handles ID sync + audit log)
      final userService = UserService();
      final username = await userService.getUsernameByUid(currentUser.uid);
      await FinanceService().addFestivalBill(
        festivalId: currentFestivalId,
        bill: newBill,
        username: username,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bill saved successfully!')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save bill: $e')),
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

  // --- 3. WEB-SAFE PREVIEW ---
  Widget _buildImagePreview() {
    if (_pickedImage == null) return const SizedBox.shrink();

    return Column(
      children: [
        const Text('Receipt Preview:'),
        const SizedBox(height: 8),
        FutureBuilder<Uint8List>(
          future: _pickedImage!.readAsBytes(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CircularProgressIndicator();
            }
            if (snapshot.hasData) {
              return Image.memory(
                snapshot.data!,
                height: 200,
                fit: BoxFit.cover,
              );
            }
            return const Text('Error loading preview');
          },
        ),
        TextButton(
          onPressed: () {
            setState(() {
              _pickedImage = null;
            });
          },
          child: const Text('Remove Image'),
        )
      ],
    );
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
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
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
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
                    ),

                    TextFormField(
                      controller: _descriptionController,
                      decoration:
                          const InputDecoration(labelText: 'Description (Optional)'),
                      maxLines: 3,
                      inputFormatters: [LengthLimitingTextInputFormatter(150)],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Date: ${DateFormat('dd/MM/yyyy').format(_selectedDate)}',
                          ),
                        ),
                        TextButton(
                          onPressed: _presentDatePicker,
                          child: const Text('Change Date'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    
                    // --- IMAGE PREVIEW WIDGET ---
                    _buildImagePreview(),
                    
                    const SizedBox(height: 16),
                    TextButton.icon(
                      icon: const Icon(Icons.camera_alt),
                      label: Text(_pickedImage == null
                          ? 'Upload Receipt (Optional)'
                          : 'Change Receipt'),
                      onPressed: _showImageSourceDialog,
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