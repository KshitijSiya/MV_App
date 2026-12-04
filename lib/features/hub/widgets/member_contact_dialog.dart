// lib/features/hub/widgets/member_contact_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';

// Add / edit a member-directory contact (Admin), moved from
// member_directory_screen.dart in T11.

final HubService _hubService = HubService();
final UserService _userService = UserService();

/// Committee roles, in display order.
const List<String> memberDesignations = [
  'President',
  'Vice President',
  'Secretary',
  'Treasurer',
  'Member',
  'Others',
];

/// Add a contact, or edit [existingMember]; can link it to a registered user.
Future<void> showAddEditMemberDialog(
  BuildContext context, {
  MemberContactModel? existingMember,
  required List<MemberContactModel> currentList,
}) async {
  final nameController = TextEditingController(text: existingMember?.name ?? '');
  final phoneController = TextEditingController(text: existingMember?.phone ?? '');
  String selectedDesignation = existingMember?.designation ?? 'Member';
  if (!memberDesignations.contains(selectedDesignation)) {
    selectedDesignation = 'Others';
  }

  String? selectedLinkedUid = existingMember?.linkedUid;
  String? selectedLinkedUsername = existingMember?.linkedUsername;
  String? selectedLinkedEmail = existingMember?.linkedEmail;

  bool isLoading = false;
  List<UserModel> registeredUsers = [];
  try {
    registeredUsers = await _userService.getAllUsers();
  } catch (_) {}

  if (!context.mounted) return;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existingMember == null ? 'Add Member Contact' : 'Edit Member Contact'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxContactNameLength)],
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(AppLimits.phoneDigits),
                ],
                decoration: const InputDecoration(
                  labelText: 'Phone Number (10 digits) *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: selectedDesignation,
                decoration: const InputDecoration(
                  labelText: 'Designation / Role *',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: memberDesignations.map((d) {
                  return DropdownMenuItem(value: d, child: Text(d));
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setDialogState(() {
                      selectedDesignation = val;
                    });
                  }
                },
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Link User Account (Optional - Admin only)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: selectedLinkedUid,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Select Registered User',
                  prefixIcon: Icon(Icons.link),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None (Unlinked)'),
                  ),
                  ...registeredUsers.map((u) {
                    return DropdownMenuItem<String?>(
                      value: u.uid,
                      child: Text(
                        '${u.username} (${u.email})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: (val) {
                  setDialogState(() {
                    selectedLinkedUid = val;
                    if (val == null) {
                      selectedLinkedUsername = null;
                      selectedLinkedEmail = null;
                    } else {
                      final matched = registeredUsers.firstWhere((u) => u.uid == val);
                      selectedLinkedUsername = matched.username;
                      selectedLinkedEmail = matched.email;
                    }
                  });
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isLoading ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: isLoading
                ? null
                : () async {
                    final name = nameController.text.trim();
                    final phone = phoneController.text.trim();

                    if (name.isEmpty || phone.length < 10) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid full name and 10-digit phone number.')),
                      );
                      return;
                    }

                    // 1. Duplicate phone validation
                    final duplicatePhone = currentList.any((m) =>
                        m.phone == phone && (existingMember == null || m.id != existingMember.id));
                    if (duplicatePhone) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('This phone number already exists in the directory.'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    // 2. Reassignment confirmation for unique titles (President, VP, Secretary, Treasurer)
                    MemberContactModel? holderToReset;
                    final uniqueRoles = ['President', 'Vice President', 'Secretary', 'Treasurer'];
                    if (uniqueRoles.contains(selectedDesignation)) {
                      final existingHolder = currentList.where((m) =>
                          m.designation == selectedDesignation &&
                          (existingMember == null || m.id != existingMember.id)).firstOrNull;

                      if (existingHolder != null) {
                        final reassignConfirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (confirmCtx) => AlertDialog(
                            title: const Text('Reassign Designation?'),
                            content: Text(
                              '${existingHolder.name} is currently the $selectedDesignation.\n\n'
                              'Would you like to assign $selectedDesignation to $name? ${existingHolder.name} will be automatically changed to Member.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(confirmCtx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(confirmCtx, true),
                                child: const Text('Reassign'),
                              ),
                            ],
                          ),
                        );

                        if (reassignConfirmed != true) {
                          return;
                        }
                        holderToReset = existingHolder;
                      }
                    }

                    if (!ctx.mounted) return;
                    setDialogState(() {
                      isLoading = true;
                    });

                    final uid = ctx.read<CurrentUserProvider>().uidOrEmpty;
                    bool ok = false;
                    try {
                      ok = await runSafeSave(ctx, () async {
                      // Reassign previous holder to Member
                      if (holderToReset != null) {
                        await _hubService.updateMemberContact(holderToReset.id, {
                          'designation': 'Member',
                        });
                      }
                      if (existingMember == null) {
                        final newMember = MemberContactModel(
                          id: '',
                          name: name,
                          phone: phone,
                          designation: selectedDesignation,
                          createdBy: uid,
                          createdAt: DateTime.now(),
                          linkedUid: selectedLinkedUid,
                          linkedUsername: selectedLinkedUsername,
                          linkedEmail: selectedLinkedEmail,
                        );
                        await _hubService.addMemberContact(newMember);
                      } else {
                        await _hubService.updateMemberContact(existingMember.id, {
                          'name': name,
                          'phone': phone,
                          'designation': selectedDesignation,
                          'linkedUid': selectedLinkedUid,
                          'linkedUsername': selectedLinkedUsername,
                          'linkedEmail': selectedLinkedEmail,
                        });
                      }
                      });
                    } finally {
                      if (ctx.mounted) {
                        setDialogState(() {
                          isLoading = false;
                        });
                      }
                    }
                    if (ok && ctx.mounted) Navigator.pop(ctx);
                  },
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(existingMember == null ? 'Add Contact' : 'Save Changes'),
          ),
        ],
      ),
    ),
  );
}
