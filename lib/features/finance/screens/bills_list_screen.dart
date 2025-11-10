import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart'; // Added this import
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/screens/add_bill_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/widgets/bill_card.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
class BillsListScreen extends StatefulWidget {
  // --- CHANGE STARTS HERE ---
  // We replaced the three separate fields (year, categoryId, categoryName)
  // with a single 'category' object. This makes our code cleaner.
  final BillCategory category;

  const BillsListScreen({
    super.key,
    required this.category,
  });
  // --- CHANGE ENDS HERE ---

  @override
  State<BillsListScreen> createState() => _BillsListScreenState();
}

class _BillsListScreenState extends State<BillsListScreen> {
  final FinanceService _financeService = FinanceService();
  // We get the current year here now
  final int _currentYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // --- MODIFIED LINE ---
        // We now get the name from the 'category' object.
        title: Text(widget.category.name),
      ),
      body: StreamBuilder<List<BillModel>>(
        stream: _financeService.getBillsStream(
          // --- MODIFIED LINES ---
          // We pass the year and the category ID from our new variables.
          year: _currentYear,
          categoryId: widget.category.id,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('No bills found in this category.'));
          }

          final bills = snapshot.data!;

          return ListView.builder(
            itemCount: bills.length,
            itemBuilder: (context, index) {
              final bill = bills[index];
              return BillCard(
                bill: bill,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BillDetailsScreen(bill: bill,categoryId: widget.category.id,),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddBillScreen(
                // --- MODIFIED LINES ---
                // We pass the required info to the AddBillScreen.
                year: _currentYear,
                categoryId: widget.category.id,
              ),
            ),
          );
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}