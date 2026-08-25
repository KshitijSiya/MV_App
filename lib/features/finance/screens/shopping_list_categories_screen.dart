import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/screens/shopping_list_items_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class ShoppingListCategoriesScreen extends StatefulWidget {
  final int year;
  const ShoppingListCategoriesScreen({super.key, required this.year});

  @override
  State<ShoppingListCategoriesScreen> createState() =>
      _ShoppingListCategoriesScreenState();
}

class _ShoppingListCategoriesScreenState
    extends State<ShoppingListCategoriesScreen> {
  final FinanceService _financeService = FinanceService();
  final TextEditingController _categoryController = TextEditingController();

  void _addCategoryDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New Shopping List Category'),
        content: TextField(
          controller: _categoryController,
          decoration: const InputDecoration(hintText: "Category Name"),
          inputFormatters: [LengthLimitingTextInputFormatter(30)],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (_categoryController.text.isNotEmpty) {
                _financeService.addShoppingListCategory(
                  year: widget.year,
                  categoryName: _categoryController.text,
                );
              }
              _categoryController.clear();
              Navigator.pop(context);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Shopping Lists - ${widget.year}'),
      ),
      body: StreamBuilder<List<BillCategory>>(
        stream: _financeService.getShoppingListCategoriesStream(widget.year),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(
                child: Text('No shopping list categories found.'));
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
                      builder: (context) => ShoppingListItemsScreen(
                        year: widget.year,
                        categoryId: category.id,
                        categoryName: category.name,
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
        onPressed: _addCategoryDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}

