// lib/features/hub/screens/member_directory_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:url_launcher/url_launcher.dart';

class MemberDirectoryScreen extends StatefulWidget {
  const MemberDirectoryScreen({super.key});

  @override
  State<MemberDirectoryScreen> createState() => _MemberDirectoryScreenState();
}

class _MemberDirectoryScreenState extends State<MemberDirectoryScreen> {
  final HubService _hubService = HubService();
  final UserService _userService = UserService();
  // Created once, not in build() (CONVENTIONS §12, T08).
  late final _contactsStream = _hubService.getMemberContactsStream();
  String _searchQuery = '';

  static const List<String> _designations = [
    'President',
    'Vice President',
    'Secretary',
    'Treasurer',
    'Member',
    'Others',
  ];

  int _getDesignationRank(String designation) {
    switch (designation) {
      case 'President':
        return 1;
      case 'Vice President':
        return 2;
      case 'Secretary':
        return 3;
      case 'Treasurer':
        return 4;
      case 'Member':
        return 5;
      case 'Others':
      default:
        return 6;
    }
  }

  Color _getDesignationColor(String designation) {
    switch (designation) {
      case 'President':
        return Colors.deepPurple;
      case 'Vice President':
        return Colors.indigo;
      case 'Secretary':
        return Colors.blue;
      case 'Treasurer':
        return Colors.amber.shade800;
      case 'Member':
        return Colors.teal;
      case 'Others':
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _showAddEditMemberDialog({
    MemberContactModel? existingMember,
    required List<MemberContactModel> currentList,
  }) async {
    final nameController = TextEditingController(text: existingMember?.name ?? '');
    final phoneController = TextEditingController(text: existingMember?.phone ?? '');
    String selectedDesignation = existingMember?.designation ?? 'Member';
    if (!_designations.contains(selectedDesignation)) {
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

    if (!mounted) return;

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
                  items: _designations.map((d) {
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

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final isAdmin = context.watch<CurrentUserProvider>().isAdmin;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Committee & Members'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60.0),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: TextField(
                  decoration: InputDecoration(
                    labelText: 'Search by name, phone, or role',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val;
                    });
                  },
                ),
              ),
            ),
          ),
          body: StreamBuilder<List<MemberContactModel>>(
            stream: _contactsStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final allMembers = snapshot.data ?? [];

              // Hierarchy sorting: President > VP > Secretary > Treasurer > Member > Others, then by Name
              allMembers.sort((a, b) {
                final rankA = _getDesignationRank(a.designation);
                final rankB = _getDesignationRank(b.designation);
                if (rankA != rankB) {
                  return rankA.compareTo(rankB);
                }
                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
              });

              final filtered = allMembers.where((m) {
                final query = _searchQuery.toLowerCase();
                return m.name.toLowerCase().contains(query) ||
                    m.phone.contains(query) ||
                    m.designation.toLowerCase().contains(query);
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.groups_outlined, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text(
                        _searchQuery.isEmpty ? 'No member contacts added yet.' : 'No members found.',
                        style: const TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final member = filtered[index];
                  final color = _getDesignationColor(member.designation);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: color.withValues(alpha: 0.15),
                            child: Text(
                              member.name.isNotEmpty ? member.name[0].toUpperCase() : 'M',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  member.name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: color.withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        member.designation,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: color,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      member.phone,
                                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                                // Admin-only linked user account badge
                                if (isAdmin && member.linkedUsername != null && member.linkedUsername!.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.deepPurple.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.link, size: 12, color: Colors.deepPurple),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            'Linked: @${member.linkedUsername} (${member.linkedEmail ?? ''})',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.deepPurple,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.phone, color: Colors.blue),
                                tooltip: 'Call',
                                onPressed: () => _launchUrl('tel:${member.phone}'),
                              ),
                              IconButton(
                                icon: const Icon(Icons.chat, color: Colors.green),
                                tooltip: 'WhatsApp',
                                onPressed: () => _launchUrl('https://wa.me/91${member.phone}'),
                              ),
                              if (isAdmin)
                                OnlineOnly(child: PopupMenuButton<String>(
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _showAddEditMemberDialog(
                                        existingMember: member,
                                        currentList: allMembers,
                                      );
                                    } else if (val == 'delete') {
                                      runSafeSave(context, () => _hubService.deleteMemberContact(member.id));
                                    }
                                  },
                                  itemBuilder: (ctx) => const [
                                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                                  ],
                                )),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          floatingActionButton: isAdmin
              ? OnlineOnly(child: FloatingActionButton(
                  onPressed: () => _showAddEditMemberDialog(currentList: []),
                  tooltip: 'Add Member',
                  child: const Icon(Icons.person_add),
                ))
              : null,
        );
      },
    );
  }
}
