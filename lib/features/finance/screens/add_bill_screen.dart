import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class AddBillScreen extends StatefulWidget {
  final String categoryId;
  const AddBillScreen({super.key, required this.categoryId});

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _totalAmountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime _selectedDate = DateTime.now();

  void _presentDatePicker() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 2, now.month, now.day);
    final pickedDate = await showDatePicker(
        context: context, initialDate: now, firstDate: firstDate, lastDate: now);
    setState(() {
      _selectedDate = pickedDate ?? _selectedDate;
    });
  }

  void _saveBill() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      final financeService = FinanceService();
      await financeService.addBill(
        categoryId: widget.categoryId,
        title: _titleController.text.trim(),
        totalAmount: double.parse(_totalAmountController.text),
        receiptDate: _selectedDate,
        description: _descriptionController.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save: ${e.toString()}')));
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _totalAmountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Expense'),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: _saveBill)],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Title *', border: OutlineInputBorder()),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a title.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _totalAmountController,
                  decoration: const InputDecoration(labelText: 'Total Amount *', prefixText: '₹ ', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Please enter an amount.';
                    if (double.tryParse(v) == null) return 'Please enter a valid number.';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: Text('Receipt Date: ${MaterialLocalizations.of(context).formatShortDate(_selectedDate)}')),
                    IconButton(onPressed: _presentDatePicker, icon: const Icon(Icons.calendar_month))
                  ],
                ),
                const Divider(),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(labelText: 'Description (Optional)', border: OutlineInputBorder()),
                  maxLines: 3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

