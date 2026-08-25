import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mv_app/features/finance/models/shopping_list_item_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class ShoppingListItemsScreen extends StatefulWidget {
  final int year;
  final String categoryId;
  final String categoryName;

  const ShoppingListItemsScreen({
    super.key,
    required this.year,
    required this.categoryId,
    required this.categoryName,
  });

  @override
  State<ShoppingListItemsScreen> createState() =>
      _ShoppingListItemsScreenState();
}

class _ShoppingListItemsScreenState extends State<ShoppingListItemsScreen> {
  final FinanceService _financeService = FinanceService();
  final TextEditingController _itemNameController = TextEditingController();

  void _showAddItemDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add New Item'),
          content: TextField(
            controller: _itemNameController,
            decoration: const InputDecoration(hintText: "Item Name"),
            inputFormatters: [LengthLimitingTextInputFormatter(30)],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (_itemNameController.text.isNotEmpty) {
                  _financeService.addShoppingListItem(
                    year: widget.year,
                    categoryId: widget.categoryId,
                    itemName: _itemNameController.text,
                  );
                  _itemNameController.clear();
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
        title: Text(widget.categoryName),
      ),
      body: StreamBuilder<List<ShoppingListItem>>(
        stream: _financeService.getShoppingListItemsStream(
          year: widget.year,
          categoryId: widget.categoryId,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('No items in this shopping list.'));
          }

          final items = snapshot.data!;

          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return ListTile(
                title: Text(
                  item.name,
                  style: TextStyle(
                    decoration: item.isPurchased
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                ),
                leading: Checkbox(
                  value: item.isPurchased,
                  onChanged: (bool? value) {
                  },
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () {
                    _financeService.deleteShoppingListItem(
                      year: widget.year,
                      categoryId: widget.categoryId,
                      itemId: item.id,
                    );
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddItemDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
