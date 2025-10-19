import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/screens/bill_categories_screen.dart';
import 'package:mv_app/features/finance/screens/shopping_list_categories_screen.dart';

class FinanceDashboardScreen extends StatefulWidget {
  const FinanceDashboardScreen({super.key});

  @override
  State<FinanceDashboardScreen> createState() => _FinanceDashboardScreenState();
}

class _FinanceDashboardScreenState extends State<FinanceDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final List<int> _years = List.generate(5, (index) => DateTime.now().year - 2 + index); // 2 years back, current, 2 years forward
  
  @override
  void initState() {
    super.initState();
    // Find the index of the current year to set as the default
    int initialIndex = _years.indexOf(DateTime.now().year);
    if (initialIndex == -1) initialIndex = 2; // Default to the middle if something goes wrong

    _tabController = TabController(length: _years.length, vsync: this, initialIndex: initialIndex);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance & Shopping'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: _years.map((year) => Tab(text: year.toString())).toList(),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: _years.map((year) {
          // Each tab view shows the options for that year
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Year $year',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                _buildModuleCard(
                  context: context,
                  icon: Icons.receipt_long,
                  title: 'Expense Bills',
                  subtitle: 'Track all expenses for events.',
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => BillCategoriesScreen(year: year)));
                  },
                ),
                const SizedBox(height: 16),
                _buildModuleCard(
                  context: context,
                  icon: Icons.shopping_cart,
                  title: 'Shopping Lists',
                  subtitle: 'Manage items to be purchased.',
                   onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => ShoppingListCategoriesScreen(year: year)));
                  },
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildModuleCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      child: ListTile(
        leading: Icon(icon, size: 40, color: Theme.of(context).primaryColor),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios),
        onTap: onTap,
      ),
    );
  }
}
