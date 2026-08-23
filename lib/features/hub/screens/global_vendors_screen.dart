import 'package:flutter/material.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

class GlobalVendorsScreen extends StatefulWidget {
  const GlobalVendorsScreen({super.key});

  @override
  State<GlobalVendorsScreen> createState() => _GlobalVendorsScreenState();
}

class _GlobalVendorsScreenState extends State<GlobalVendorsScreen> {
  final HubService _hubService = HubService();
  final AuthService _authService = AuthService();

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Global Vendor Directory'),
      ),
      body: StreamBuilder<List<VendorModel>>(
        stream: _hubService.getGlobalVendorsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final vendors = snapshot.data ?? [];

          if (vendors.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.phone, size: 56, color: Theme.of(context).colorScheme.primary.withOpacity(0.4)),
                    const SizedBox(height: 16),
                    Text('No vendors yet',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: vendors.length,
            itemBuilder: (context, index) {
              final vendor = vendors[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(Icons.person, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (vendor.notes.isNotEmpty)
                        Text(vendor.notes, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('Linked to ${vendor.festivalIds.length} festivals', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.phone, color: Colors.green),
                        tooltip: 'Call',
                        onPressed: () => _launchUrl('tel:${vendor.phone}'),
                      ),
                      _buildVendorPopupMenu(vendor),
                    ],
                  ),
                  isThreeLine: vendor.notes.isNotEmpty,
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddVendorDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildVendorPopupMenu(VendorModel vendor) {
    return StreamBuilder<String>(
      stream: _authService.getUserRoleStream(),
      builder: (context, snapshot) {
        final role = snapshot.data ?? 'Viewer';
        final user = _authService.getCurrentUser();
        final canDelete = role == 'Admin' || (user?.uid == vendor.createdBy && DateTime.now().difference(vendor.createdAt).inHours <= 1);

        return PopupMenuButton<String>(
          onSelected: (val) {
            if (val == 'info') {
              _showVendorAuditLog(vendor);
            } else if (val == 'delete' && canDelete) {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Vendor?'),
                  content: Text('Delete "${vendor.name}" globally? This removes them from all festivals.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                    TextButton(
                      onPressed: () {
                        _hubService.deleteVendor(vendor.id);
                        Navigator.pop(ctx);
                      },
                      child: const Text('Delete', style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              );
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'info', child: Text('View Log / Info')),
            if (canDelete)
              const PopupMenuItem(value: 'delete', child: Text('Delete Globally', style: TextStyle(color: Colors.red))),
          ],
        );
      }
    );
  }

  void _showVendorAuditLog(VendorModel vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vendor Info'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Name: ${vendor.name}'),
            Text('Phone: ${vendor.phone}'),
            const SizedBox(height: 12),
            const Text('Audit Log', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Added By: ${vendor.createdBy}'), 
            Text('Added On: ${DateFormat.yMMMd().add_jm().format(vendor.createdAt)}'),
            if (vendor.originFestivalName != null)
              Text('Originally Created In: ${vendor.originFestivalName} ${vendor.originYear}'),
            const SizedBox(height: 12),
            Text('Linked Festivals: ${vendor.festivalIds.length}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showAddVendorDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Global Vendor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Vendor Name'),
                autofocus: true,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone Number'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty && phoneController.text.trim().isNotEmpty) {
                final user = _authService.getCurrentUser();
                _hubService.addGlobalVendor(
                  VendorModel(
                    id: '',
                    name: nameController.text.trim(),
                    phone: phoneController.text.trim(),
                    notes: notesController.text.trim(),
                    festivalIds: [], // Default to Common/Global
                    originFestivalName: 'Global Directory',
                    originYear: DateTime.now().year,
                    createdBy: user?.uid ?? '',
                    createdAt: DateTime.now(),
                  ),
                );
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
