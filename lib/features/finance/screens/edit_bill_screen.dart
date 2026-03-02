// lib/features/finance/screens/edit_bill_screen.dart
// --- WEB-COMPATIBLE + CLOUDINARY INTEGRATION ---

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';

class EditBillScreen extends StatefulWidget {
  final BillModel bill;
  final String categoryId;

  const EditBillScreen({
    super.key,
    required this.bill,
    required this.categoryId,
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

  // ADDED: Instance of StorageService
  final StorageService _storageService = StorageService();

  XFile? _newImage;
  String? _existingImageUrl;
  bool _isLoading = false;
  bool _isDeletingImage = false; // Track if user clicked "Remove"

  @override
  void initState() {
    super.initState();
    
    // RBAC Check: Verify user has permission to edit
    _checkEditPermission();
    
    _titleController = TextEditingController(text: widget.bill.title);
    _amountController =
        TextEditingController(text: widget.bill.totalAmount.toString());
    _descriptionController =
        TextEditingController(text: widget.bill.description);
    _paidByController = TextEditingController(text: widget.bill.paidBy ?? '');
    _isReimbursement = widget.bill.isReimbursement;
    _selectedDate = widget.bill.receiptDate;
    _existingImageUrl = widget.bill.receiptUrl;
  }

  /// Check if current user has permission to edit this bill
  /// Pops screen if permission denied
  void _checkEditPermission() {
    final authService = AuthService();
    final currentUser = authService.getCurrentUser();
    
    authService.getUserRoleStream().first.then((role) {
      if (currentUser == null) {
        Navigator.of(context).pop();
        return;
      }
      
      final canEdit = PermissionService.canEditBill(
        bill: widget.bill,
        currentUserUid: currentUser.uid,
        currentUserRole: role,
      );
      
      if (!canEdit) {
        if (mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Edit permission denied. Can only edit own bills within 1 hour.'),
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
        _newImage = image;
        _isDeletingImage = false; // New image overrides delete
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

  void _removeImage() {
    setState(() {
      _newImage = null;
      _isDeletingImage = true;
    });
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
  Future<void> _updateBill() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Real-time permission check (in case window expired)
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
      bill: widget.bill,
      currentUserUid: currentUser.uid,
      currentUserRole: role,
    );
    
    if (!canEdit) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Edit window closed (1 hour limit)')),
        );
      }
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      String? imageUrl = widget.bill.receiptUrl;
      String? storagePath = widget.bill.storagePath;

      // CASE A: User picked a NEW image
      if (_newImage != null) {
        final String billImageId = '${DateTime.now().millisecondsSinceEpoch}_${widget.bill.id}';
        imageUrl = await _storageService.uploadReceiptImage(_newImage!, billImageId);
        storagePath = null;
      } 
      // CASE B: User removed existing image
      else if (_isDeletingImage) {
        imageUrl = null;
        storagePath = null;
      }

      // Update Firestore with new timestamps and editor tracking
      final updatedBill = BillModel(
        id: widget.bill.id,
        title: _titleController.text,
        totalAmount: int.parse(_amountController.text),
        description: _descriptionController.text,
        receiptDate: _selectedDate,
        year: widget.bill.year,
        createdBy: widget.bill.createdBy,
        isDeleted: widget.bill.isDeleted,
        createdAt: widget.bill.createdAt,
        updatedAt: DateTime.now(),
        lastEditedBy: currentUser.uid,
        receiptUrl: imageUrl,
        storagePath: storagePath,
        paidBy: _paidByController.text.isEmpty ? null : _paidByController.text,
        isReimbursement: _isReimbursement,
      );

      // Save using FinanceService (handles audit log)
      final username = await UserService().getUsernameByUid(currentUser.uid) ?? 'Unknown';
      await FinanceService().updateBill(
        categoryId: widget.categoryId,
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
          SnackBar(content: Text('Error updating bill: $e')),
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

  // --- 3. WEB-SAFE IMAGE PREVIEW ---
  Widget _buildImagePreview() {
    // Case 1: New Image Selected
    if (_newImage != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: FutureBuilder<Uint8List>(
          future: _newImage!.readAsBytes(),
          builder: (context, snapshot) {
             if (snapshot.hasData) {
               return Image.memory(snapshot.data!, height: 200, fit: BoxFit.cover, width: double.infinity);
             }
             return Container(height: 200, color: Colors.grey[200], child: const Center(child: CircularProgressIndicator()));
          },
        ),
      );
    }
    // Case 2: Existing Image (and NOT deleted)
    if (_existingImageUrl != null && !_isDeletingImage) {
      final String optimizedUrl = StorageService.getOptimizedImageUrl(
        _existingImageUrl!,
        maxWidth: 1600,
      );
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          optimizedUrl,
          height: 200,
          width: double.infinity,
          fit: BoxFit.cover,
          loadingBuilder: (ctx, child, progress) {
             if (progress == null) return child;
             return Container(height: 200, color: Colors.grey[200], child: const Center(child: CircularProgressIndicator()));
          },
        ),
      );
    }
    // Case 3: No Image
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
      appBar: AppBar(title: const Text('Edit Bill')),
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
                      decoration: const InputDecoration(labelText: 'Title'),
                      validator: (val) =>
                          val == null || val.isEmpty ? 'Enter a title' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [AmountInputFormatter()],
                      validator: (val) {
                        if (val == null || val.isEmpty) return 'Enter amount';
                        if (int.tryParse(val) == null) return 'Invalid number';
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),
                    SwitchListTile(
                      title: Text(
                        _isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund',
                        style: TextStyle(
                          color: _isReimbursement ? Colors.red : Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      value: _isReimbursement,
                      onChanged: (val) => setState(() => _isReimbursement = val),
                    ),
                    TextFormField(
                      controller: _paidByController,
                      decoration: const InputDecoration(labelText: 'Paid By (Optional)'),
                    ),

                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _descriptionController,
                      decoration: const InputDecoration(labelText: 'Description (Optional)'),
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
                          onPressed: _presentDatePicker,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    
                    const Text(
                      'Receipt (Optional)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),

                    // --- IMAGE PREVIEW WIDGET ---
                    _buildImagePreview(),
                    const SizedBox(height: 8),

                    // --- BUTTON ROW ---
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Change'),
                            onPressed: _showImageSourceDialog,
                          ),
                        ),
                        if (_newImage != null || (_existingImageUrl != null && !_isDeletingImage)) ...[
                           const SizedBox(width: 8),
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
                        ]
                      ],
                    ),

                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _updateBill,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(
                           fontSize: 18, fontWeight: FontWeight.bold),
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