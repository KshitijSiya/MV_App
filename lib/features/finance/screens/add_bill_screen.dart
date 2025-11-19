// lib/features/finance/screens/add_bill_screen.dart
// --- WEB-COMPATIBLE + ORIGINAL UI ---

import 'package:flutter/foundation.dart'; // For kIsWeb & Uint8List
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';

class AddBillScreen extends StatefulWidget {
  final BillCategory category;

  const AddBillScreen({super.key, required this.category});

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  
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
      final XFile? image = await picker.pickImage(source: source);
      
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

  // --- 2. WEB-SAFE SAVE ---
  Future<void> _saveBill() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final int currentYear = widget.category.year;
    final String currentCategoryId = widget.category.id;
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
      String? imagePath;

      if (_pickedImage != null) {
        // 1. Create unique path
        final String fileName =
            '${DateTime.now().millisecondsSinceEpoch}_${_pickedImage!.name}';
        final String path = 'receipts/$currentYear/$currentCategoryId/$fileName';
        imagePath = path;

        final Reference storageRef =
            FirebaseStorage.instance.ref().child(imagePath);

        // 2. Upload using BYTES (Web-Safe)
        final Uint8List imageBytes = await _pickedImage!.readAsBytes();
        await storageRef.putData(imageBytes, SettableMetadata(contentType: 'image/jpeg'));

        // 3. Get URL
        imageUrl = await storageRef.getDownloadURL();
      }

      // 4. Create Bill Model
      final newBill = BillModel(
        id: '', 
        title: _titleController.text,
        totalAmount: double.parse(_amountController.text),
        description: _descriptionController.text,
        receiptDate: _selectedDate,
        year: currentYear,
        createdBy: currentUser.uid,
        isDeleted: false,
        receiptUrl: imageUrl,
        storagePath: imagePath,
      );

      // 5. Save to Firestore
      await FirebaseFirestore.instance
          .collection('bill_categories')
          .doc(currentCategoryId)
          .collection('bills')
          .add(newBill.toMap());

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
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a title';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(labelText: 'Amount'),
                      keyboardType: TextInputType.number,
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
                    TextFormField(
                      controller: _descriptionController,
                      decoration:
                          const InputDecoration(labelText: 'Description'),
                      maxLines: 3,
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
                          ? 'Upload Receipt'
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