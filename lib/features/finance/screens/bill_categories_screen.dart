import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/screens/bills_list_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class BillCategoriesScreen extends StatefulWidget {
  final int year;

  const BillCategoriesScreen({super.key, required this.year});

  @override
  State<BillCategoriesScreen> createState() => _BillCategoriesScreenState();
}

class _BillCategoriesScreenState extends State<BillCategoriesScreen> {
  final FinanceService _financeService = FinanceService();
  final TextEditingController _categoryNameController = TextEditingController();

  void _showAddCategoryDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add New Category'),
          content: TextField(
            controller: _categoryNameController,
            decoration: const InputDecoration(hintText: "Category Name"),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (_categoryNameController.text.isNotEmpty) {
                  _financeService.addBillCategory(
                    year: widget.year,
                    categoryName: _categoryNameController.text,
                  );
                  _categoryNameController.clear();
                  Navigator.pop(context);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Bill Categories - ${widget.year}'),
      ),
      body: StreamBuilder<List<BillCategory>>(
        stream: _financeService.getBillCategoriesStream(widget.year),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('No categories found.'));
          }

          final categories = snapshot.data!;

          return ListView.builder(
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final category = categories[index];
              return ListTile(
                title: Text(category.name),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BillsListScreen(
                        category: category,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddCategoryDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
