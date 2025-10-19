import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/screens/shopping_list_items_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class ShoppingListCategoriesScreen extends StatefulWidget {
  final int year;
  const ShoppingListCategoriesScreen({super.key, required this.year});

  @override
  State<ShoppingListCategoriesScreen> createState() => _ShoppingListCategoriesScreenState();
}

class _ShoppingListCategoriesScreenState extends State<ShoppingListCategoriesScreen> {
  final FinanceService _financeService = FinanceService();

  void _showAddCategoryDialog() {
    final TextEditingController categoryController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Shopping List'),
        content: TextField(
          controller: categoryController,
          autofocus: true,
          decoration: const InputDecoration(hintText: "e.g., Ganpati Items"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (categoryController.text.isNotEmpty) {
                _financeService.addShoppingListCategory(categoryController.text.trim(), widget.year);
              }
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
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddCategoryDialog,
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _financeService.getShoppingListCategoriesStream(widget.year),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Error loading lists.'));
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return const Center(child: Text('No shopping lists created yet.'));

          return ListView(
            children: snapshot.data!.docs.map((doc) {
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ListTile(
                  title: Text(doc['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () {
                     Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ShoppingListItemsScreen(
                          categoryId: doc.id,
                          categoryName: doc['name'],
                        ),
                      ),
                    );
                  },
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}
