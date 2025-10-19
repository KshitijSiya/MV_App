import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class ShoppingListItemsScreen extends StatefulWidget {
  final String categoryId;
  final String categoryName;
  const ShoppingListItemsScreen({super.key, required this.categoryId, required this.categoryName});

  @override
  State<ShoppingListItemsScreen> createState() => _ShoppingListItemsScreenState();
}

class _ShoppingListItemsScreenState extends State<ShoppingListItemsScreen> {
  final FinanceService _financeService = FinanceService();
  final TextEditingController _itemController = TextEditingController();

  void _showAddItemDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Item'),
        content: TextField(
          controller: _itemController,
          autofocus: true,
          decoration: const InputDecoration(hintText: "Enter item name"),
        ),
        actions: [
          TextButton(onPressed: () { Navigator.pop(context); _itemController.clear(); }, child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (_itemController.text.isNotEmpty) {
                _financeService.addShoppingListItem(widget.categoryId, _itemController.text);
              }
              Navigator.pop(context);
              _itemController.clear();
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
        title: Text(widget.categoryName),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddItemDialog,
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _financeService.getShoppingListItemsStream(widget.categoryId),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Something went wrong'));
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return const Center(child: Text('No items added yet.'));

          return ListView.builder(
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final doc = snapshot.data!.docs[index];
              return ListTile(
                title: Text(doc['name']),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _financeService.deleteShoppingListItem(widget.categoryId, doc.id),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
