import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Needed for input formatters
import 'package:mv_app/features/finance/models/expense_item_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class AddBillScreen extends StatefulWidget {
  const AddBillScreen({super.key});

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final TextEditingController _vendorController = TextEditingController();

  // We now need controllers for each field in each row
  final List<TextEditingController> _nameControllers = [];
  final List<TextEditingController> _qtyControllers = [];
  final List<TextEditingController> _costControllers = [];
  DateTime _selectedDate = DateTime.now();

  double _overallTotal = 0.0;

  @override
  void initState() {
    super.initState();
    _addItemRow(); // Start with one empty item row
  }

  void _addItemRow() {
    setState(() {
      _nameControllers.add(TextEditingController());
      // Default quantity to '1'
      _qtyControllers.add(TextEditingController(text: '1')); 
      _costControllers.add(TextEditingController());
      _calculateOverallTotal();
    });
  }

  void _removeItemRow(int index) {
    setState(() {
      // Dispose controllers before removing
      _nameControllers[index].dispose();
      _qtyControllers[index].dispose();
      _costControllers[index].dispose();

      _nameControllers.removeAt(index);
      _qtyControllers.removeAt(index);
      _costControllers.removeAt(index);
      _calculateOverallTotal();
    });
  }

  // New function to calculate the total of all items
  void _calculateOverallTotal() {
    double total = 0.0;
    for (int i = 0; i < _costControllers.length; i++) {
      final int qty = int.tryParse(_qtyControllers[i].text) ?? 1;
      final double cost = double.tryParse(_costControllers[i].text) ?? 0.0;
      total += qty * cost;
    }
    setState(() {
      _overallTotal = total;
    });
  }
  
  void _presentDatePicker() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 1, now.month, now.day);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: firstDate,
      lastDate: now,
    );
    setState(() {
      _selectedDate = pickedDate ?? _selectedDate;
    });
  }

  void _saveBill() async {
    final List<ExpenseItem> currentItems = [];
    for (int i = 0; i < _nameControllers.length; i++) {
      final String name = _nameControllers[i].text.trim();
      final int qty = int.tryParse(_qtyControllers[i].text) ?? 0;
      final double cost = double.tryParse(_costControllers[i].text) ?? 0.0;

      if (name.isNotEmpty && qty > 0 && cost > 0) {
        currentItems.add(ExpenseItem(name: name, quantity: qty, cost: cost));
      }
    }

    if (currentItems.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one valid item.')),
      );
      return;
    }

    // THIS IS THE MISSING LOGIC THAT USES THE FINANCE SERVICE
    final financeService = FinanceService();
    try {
      await financeService.addBill(
        vendorName: _vendorController.text.trim(),
        receiptDate: _selectedDate, 
        items: currentItems,
        category: "Ganpati 2025", // Hardcoded for now
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bill saved successfully!')),
        );
        Navigator.pop(context); // Go back to the previous screen
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save bill: ${e.toString()}')),
        );
      }
    }
  }

  @override
  void dispose() {
    _vendorController.dispose();
    for (var c in _nameControllers) { c.dispose(); }
    for (var c in _qtyControllers) { c.dispose(); }
    for (var c in _costControllers) { c.dispose(); }
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add New Bill'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _saveBill),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _vendorController,
                decoration: const InputDecoration(labelText: 'Vendor Name (Optional)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              // Date Picker Row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Receipt Date: ${MaterialLocalizations.of(context).formatShortDate(_selectedDate)}',
                    ),
                  ),
                  IconButton(
                    onPressed: _presentDatePicker,
                    icon: const Icon(Icons.calendar_month),
                  )
                ],
              ),

              const SizedBox(height: 24),
              const Text('Items', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Divider(),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _nameControllers.length,
                itemBuilder: (context, index) {
                  // Logic for calculating individual row total
                  final int qty = int.tryParse(_qtyControllers[index].text) ?? 1;
                  final double cost = double.tryParse(_costControllers[index].text) ?? 0.0;
                  final double itemTotal = qty * cost;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Item Name TextField
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: _nameControllers[index],
                                decoration: const InputDecoration(labelText: 'Item Name *', border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Remove Row Button
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                              onPressed: () => _removeItemRow(index),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            // Quantity TextField
                            Expanded(
                              flex: 1,
                              child: TextField(
                                controller: _qtyControllers[index],
                                decoration: const InputDecoration(labelText: 'Qty', border: OutlineInputBorder()),
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly], // Ensures only numbers can be entered
                                onChanged: (value) => _calculateOverallTotal(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Unit Cost TextField
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _costControllers[index],
                                decoration: const InputDecoration(labelText: 'Unit Cost *', border: OutlineInputBorder()),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (value) => _calculateOverallTotal(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Display for Item Total
                            Expanded(
                              flex: 2,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Total',
                                  border: OutlineInputBorder(borderSide: BorderSide.none),
                                ),
                                child: Text(
                                  itemTotal.toStringAsFixed(2),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _addItemRow,
                icon: const Icon(Icons.add),
                label: const Text('Add Another Item'),
              ),
              const Divider(),
              // Display for Overall Total
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Text('Overall Total: ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('₹${_overallTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}