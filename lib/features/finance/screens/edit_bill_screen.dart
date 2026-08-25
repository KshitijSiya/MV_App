// lib/features/finance/screens/edit_bill_screen.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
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

  XFile? _newImage;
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
    final authService = AuthService();
    final currentUser = authService.getCurrentUser();
    
    authService.getUserRoleStream().first.then((role) {
      if (currentUser == null) {
        Navigator.of(context).pop();
        return;
      }
      
      final canEdit = PermissionService.canEditBill(
        bill: widget.festivalBill,
        currentUserUid: currentUser.uid,
        currentUserRole: role,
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
        _newImage = image;
        _isDeletingImage = false; 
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

    final authService = AuthService();
    final currentUser = authService.getCurrentUser();
    final role = await authService.getUserRoleStream().first;

    if (currentUser == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not logged in')),
        );
      }
      return;
    }
    
    final canEdit = PermissionService.canEditBill(
      bill: widget.festivalBill,
      currentUserUid: currentUser.uid,
      currentUserRole: role,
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

    try {
      String? imageUrl = widget.festivalBill.receiptUrl;
      String? storagePath = widget.festivalBill.storagePath;

      if (_newImage != null) {
        final String billImageId = '${DateTime.now().millisecondsSinceEpoch}_${widget.festivalBill.id}';
        imageUrl = await _storageService.uploadReceiptImage(_newImage!, billImageId);
        storagePath = null;
      } 
      else if (_isDeletingImage) {
        imageUrl = null;
        storagePath = null;
      }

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
        lastEditedBy: currentUser.uid,
        receiptUrl: imageUrl,
        storagePath: storagePath,
        paidBy: _paidByController.text.isEmpty ? null : _paidByController.text,
        isReimbursement: _isReimbursement,
      );

      final username = await UserService().getUsernameByUid(currentUser.uid);
      await FinanceService().updateFestivalBill(
        festivalId: widget.festivalBill.festivalId,
        bill: updatedBill,
        editedBy: currentUser.uid,
        editedByUsername: username,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bill updated successfully!')),
        );
        Navigator.of(context).pop();
        Navigator.of(context).pop();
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

  Widget _buildImagePreview() {
    if (_newImage != null) {
      return Column(
        children: [
          const Text('New Image Preview:'),
          const SizedBox(height: 8),
          FutureBuilder<Uint8List>(
            future: _newImage!.readAsBytes(),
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
            onPressed: _removeExistingImage,
            child: const Text('Remove Image'),
          )
        ],
      );
    }

    final String? rawDisplayUrl = _existingImageUrl ?? widget.festivalBill.imageUrl;
    final String? displayUrl = rawDisplayUrl == null
        ? null
        : StorageService.getOptimizedImageUrl(rawDisplayUrl, maxWidth: 800);

    if (displayUrl != null && displayUrl.isNotEmpty) {
      return Column(
        children: [
          const Text('Current Image:'),
          const SizedBox(height: 8),
          Image.network(
            displayUrl,
            height: 200,
            fit: BoxFit.cover,
          ),
          TextButton(
            onPressed: _removeExistingImage,
            child: const Text('Remove Current Image', style: TextStyle(color: Colors.red)),
          ),
        ],
      );
    }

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
          'No receipt image uploaded.',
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
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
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
                      inputFormatters: [LengthLimitingTextInputFormatter(150)],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _paidByController,
                      decoration: const InputDecoration(
                        labelText: 'Paid By (Optional)',
                        hintText: 'e.g. Society Treasurer, Member Name',
                        border: OutlineInputBorder(),
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Date: ${DateFormat.yMMMd().format(_selectedDate)}',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: _presentDatePicker,
                          child: const Text('Choose Date'),
                        ),
                      ],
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
                    _buildImagePreview(),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _showImageSourceDialog,
                      icon: const Icon(Icons.add_a_photo),
                      label: const Text('Change Receipt Image'),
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