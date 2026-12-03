// lib/core/widgets/vendor_tile.dart

import 'package:flutter/material.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:url_launcher/url_launcher.dart';

/// One vendor in a list: name, phone (with a Material phone icon, not an
/// emoji), call and WhatsApp buttons, and an optional delete menu.
/// Tapping it shows the vendor's details.
class VendorTile extends StatelessWidget {
  const VendorTile({
    super.key,
    required this.vendor,
    this.canDelete = false,
    this.onDelete,
  });

  final VendorModel vendor;

  /// Show the delete menu (decided by the caller from PermissionService).
  final bool canDelete;
  final VoidCallback? onDelete;

  static Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showDetails(BuildContext context) {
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Icon(Icons.person, color: scheme.onPrimaryContainer),
        ),
        title: Text(vendor.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Row(
          children: [
            Icon(Icons.phone, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                vendor.phone,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.phone, color: Colors.green),
              tooltip: 'Call',
              onPressed: () => _launch('tel:${vendor.phone}'),
            ),
            IconButton(
              icon: const Icon(Icons.chat, color: Colors.teal),
              tooltip: 'WhatsApp',
              onPressed: () => _launch('https://wa.me/91${vendor.phone}'),
            ),
            if (canDelete && onDelete != null)
              OnlineOnly(child: PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'delete') onDelete!();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete Vendor', style: TextStyle(color: Colors.red)),
                  ),
                ],
              )),
          ],
        ),
        onTap: () => _showDetails(context),
      ),
    );
  }
}
