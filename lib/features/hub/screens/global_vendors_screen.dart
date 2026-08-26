import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_contacts/models/permissions/permission_type.dart';

class GlobalVendorsScreen extends StatefulWidget {
  const GlobalVendorsScreen({super.key});

  @override
  State<GlobalVendorsScreen> createState() => _GlobalVendorsScreenState();
}

class _GlobalVendorsScreenState extends State<GlobalVendorsScreen> {
  final HubService _hubService = HubService();
  final AuthService _authService = AuthService();
  String _vendorSearchQuery = '';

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
        stream: _hubService.getGlobalVendorsStream(),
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
                    Icon(Icons.phone, size: 56, color: Theme.of(context).colorScheme.primary.withOpacity(0.4)),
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
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Icon(Icons.person, color: Theme.of(context).colorScheme.onPrimaryContainer),
                  ),
                  title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('📞 ${vendor.phone}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.phone, color: Colors.green),
                        tooltip: 'Call',
                        onPressed: () => _launchUrl('tel:${vendor.phone}'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chat, color: Colors.teal),
                        tooltip: 'WhatsApp',
                        onPressed: () => _launchUrl('https://wa.me/91${vendor.phone}'),
                      ),
                      _buildVendorPopupMenu(vendor),
                    ],
                  ),
                  onTap: () => _showVendorDetailDialog(vendor),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder<String>(
        stream: _authService.getUserRoleStream(),
        builder: (context, snapshot) {
          final role = snapshot.data ?? 'Viewer';
          if (role == 'Viewer') return const SizedBox.shrink();
          return FloatingActionButton(
            onPressed: () => _showAddVendorDialog(),
            child: const Icon(Icons.add),
          );
        },
      ),
    );
  }

  void _showVendorDetailDialog(VendorModel vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(vendor.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Phone: ${vendor.phone}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (vendor.notes.isNotEmpty) ...[
              const Text('Notes:', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(vendor.notes),
              const SizedBox(height: 8),
            ],
            Text('Added by: ${vendor.creatorName}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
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

        if (!canDelete) return const SizedBox.shrink();

        return PopupMenuButton<String>(
          onSelected: (val) {
            if (val == 'delete' && canDelete) {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Vendor?'),
                  content: Text('Delete "${vendor.name}"?'),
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
            } else if (val == 'delete' && !canDelete) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only Admin or Creator within 1 hour can delete')));
            }
          },
          itemBuilder: (context) => [
            if (canDelete)
              const PopupMenuItem(value: 'delete', child: Text('Delete Vendor', style: TextStyle(color: Colors.red))),
          ],
        );
      }
    );
  }

  void _showAddVendorDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Vendor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Vendor Name',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.contact_phone),
                    tooltip: 'Import from Contacts',
                    onPressed: () async {
                      if (kIsWeb) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contact picker not available on Web')));
                        return;
                      }
                      
                      final hasPerm = await FlutterContacts.permissions.has(PermissionType.read);
                      if (!hasPerm) {
                        final status = await FlutterContacts.permissions.request(PermissionType.read);
                        if (status.name != 'granted' && status.name != 'limited') {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contacts permission denied')));
                          }
                          return;
                        }
                      }
                      
                      try {
                        final contact = await FlutterContacts.native.showPicker(properties: {ContactProperty.phone});
                        if (contact != null && context.mounted) {
                          setState(() {
                            nameController.text = (contact.displayName ?? '').length > 30 ? (contact.displayName ?? '').substring(0, 30) : (contact.displayName ?? '');
                            if (contact.phones.isNotEmpty) {
                              String p = contact.phones.first.number.replaceAll(RegExp(r'[^0-9]'), '');
                              if (p.length > 10) p = p.substring(p.length - 10);
                              phoneController.text = p;
                            }
                          });
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to pick contact: $e')));
                        }
                      }
                    },
                  )
                ),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone Number (10 digits)'),
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final phone = phoneController.text.trim();
              if (name.isEmpty || phone.isEmpty) return;

              Future<void> saveVendor() async {
                final user = _authService.getCurrentUser();
                final userName = await _authService.getCurrentUserName();
                _hubService.addGlobalVendor(
                  VendorModel(
                    id: '',
                    name: name,
                    phone: phone,
                    notes: '',
                    createdBy: user?.uid ?? '',
                    creatorName: userName,
                    createdAt: DateTime.now(),
                  ),
                );
                if (mounted) Navigator.pop(ctx);
              }

              if (phone.length < 10) {
                showDialog(
                  context: context,
                  builder: (confirmCtx) => AlertDialog(
                    title: const Text('Short Phone Number'),
                    content: const Text('This phone number is less than 10 digits. Are you sure you want to save it?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(confirmCtx), child: const Text('Cancel')),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(confirmCtx);
                          saveVendor();
                        },
                        child: const Text('Yes, Save'),
                      ),
                    ],
                  )
                );
              } else {
                saveVendor();
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
