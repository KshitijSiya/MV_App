import 'package:flutter/material.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/vendor_tile.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/hub/widgets/add_vendor_dialog.dart';
import 'package:provider/provider.dart';

class GlobalVendorsScreen extends StatefulWidget {
  const GlobalVendorsScreen({super.key});

  @override
  State<GlobalVendorsScreen> createState() => _GlobalVendorsScreenState();
}

class _GlobalVendorsScreenState extends State<GlobalVendorsScreen> {
  final HubService _hubService = HubService();
  // Created once, not in build() (CONVENTIONS §12, T08).
  late final _vendorsStream = _hubService.getGlobalVendorsStream();
  String _vendorSearchQuery = '';

  @override
  Widget build(BuildContext context) {
    final user = context.watch<CurrentUserProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vendor Directory'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search vendors by name or phone...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
              onChanged: (val) {
                setState(() {
                  _vendorSearchQuery = val;
                });
              },
            ),
          ),
        ),
      ),
      body: StreamBuilder<List<VendorModel>>(
        stream: _vendorsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          var vendors = snapshot.data ?? [];

          if (_vendorSearchQuery.trim().isNotEmpty) {
            final query = _vendorSearchQuery.toLowerCase();
            vendors = vendors.where((v) {
              return v.name.toLowerCase().contains(query) || v.phone.toLowerCase().contains(query) || v.notes.toLowerCase().contains(query);
            }).toList();
          }

          if (vendors.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.phone, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
                    const SizedBox(height: 16),
                    Text('No vendors found',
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
              return VendorTile(
                vendor: vendor,
                canDelete: PermissionService.canManageHubItem(
                  createdBy: vendor.createdBy,
                  createdAt: vendor.createdAt,
                  currentUserUid: user.uidOrEmpty,
                  currentUserRole: user.role,
                ) && user.isLoaded,
                onDelete: () => _confirmDeleteVendor(vendor),
              );
            },
          );
        },
      ),
      // Hidden until the role has loaded, and for Viewers (CONVENTIONS §7).
      floatingActionButton: user.canWrite
          ? OnlineOnly(child: FloatingActionButton(
              onPressed: () => showAddVendorDialog(context),
              child: const Icon(Icons.add),
            ))
          : null,
    );
  }

  void _confirmDeleteVendor(VendorModel vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Vendor?'),
        content: Text('Delete "${vendor.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Delete',
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final ok = await runSafeSave(ctx, () => _hubService.deleteVendor(vendor.id));
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }
}
