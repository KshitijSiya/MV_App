// lib/features/hub/screens/hub/vendors_section.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/hub/screens/hub/hub_section_helpers.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:mv_app/core/widgets/vendor_tile.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/widgets/add_vendor_dialog.dart';

/// The global vendor directory, shown in each festival's Hub (D32).
/// Vendors are global, so a festival lock doesn't hide their controls.
class VendorsSection extends StatefulWidget {
  const VendorsSection({
    super.key,
    required this.festival,
    required this.isLocked,
    required this.stream,
    required this.searchQuery,
    required this.onSearchChanged,
  });

  final FestivalModel festival;

  /// The festival is locked (T10): its write controls are hidden.
  final bool isLocked;
  final Stream<List<VendorModel>> stream;

  /// Search text; kept by [HubTab] so it survives switching sections.
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  @override
  State<VendorsSection> createState() => _VendorsSectionState();
}

class _VendorsSectionState extends State<VendorsSection> with HubSectionHelpers<VendorsSection> {
  final HubService _hubService = HubService();

  bool get _locked => widget.isLocked;

  @override
  bool get isHubLocked => _locked;

  // ==========================================
  // 📞 VENDOR DIRECTORY (GLOBAL)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search vendors by name or phone...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: (val) {
              widget.onSearchChanged(val);
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<List<VendorModel>>(
            stream: widget.stream,
            builder: (context, snapshot) {
              var allVendors = snapshot.data ?? [];
              
              if (widget.searchQuery.trim().isNotEmpty) {
                final query = widget.searchQuery.toLowerCase();
                allVendors = allVendors.where((v) {
                  return v.name.toLowerCase().contains(query) || v.phone.toLowerCase().contains(query) || v.notes.toLowerCase().contains(query);
                }).toList();
              }

              if (allVendors.isEmpty) {
                return buildEmptyState(Icons.phone, 'No vendors found');
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                itemCount: allVendors.length,
                itemBuilder: (context, index) {
                  final vendor = allVendors[index];
                  final user = context.watch<CurrentUserProvider>();
                  return VendorTile(
                    vendor: vendor,
                    canDelete: PermissionService.canManageHubItem(
                      createdBy: vendor.createdBy,
                      createdAt: vendor.createdAt,
                      currentUserUid: user.uidOrEmpty,
                      currentUserRole: user.role,
                    ),
                    onDelete: () => showDeleteConfirmation(
                        'Delete "${vendor.name}"?', () => _hubService.deleteVendor(vendor.id)),
                  );
                },
              );
            },
          ),
        ),
        buildAddButton('Add Vendor', () => showAddVendorDialog(context), festivalItem: false),
      ],
    );
  }
}
