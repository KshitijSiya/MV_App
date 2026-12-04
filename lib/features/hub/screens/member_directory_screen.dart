// lib/features/hub/screens/member_directory_screen.dart

import 'package:flutter/material.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/features/hub/widgets/member_contact_dialog.dart';

class MemberDirectoryScreen extends StatefulWidget {
  const MemberDirectoryScreen({super.key});

  @override
  State<MemberDirectoryScreen> createState() => _MemberDirectoryScreenState();
}

class _MemberDirectoryScreenState extends State<MemberDirectoryScreen> {
  final HubService _hubService = HubService();
  // Created once, not in build() (CONVENTIONS §12, T08).
  late final _contactsStream = _hubService.getMemberContactsStream();
  String _searchQuery = '';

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
                                      showAddEditMemberDialog(
                                        context,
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
                  onPressed: () => showAddEditMemberDialog(context, currentList: []),
                  tooltip: 'Add Member',
                  child: const Icon(Icons.person_add),
                ))
              : null,
        );
      },
    );
  }
}
