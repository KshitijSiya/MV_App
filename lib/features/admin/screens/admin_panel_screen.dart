import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/admin/screens/trash_tab.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final UserService _userService = UserService();

  // Created once, not in build() (CONVENTIONS §12, T08).
  late final Stream<List<UserModel>> _usersStream = _userService.getAllUsersStream();
  late final Stream<AdminTransferModel?> _pendingTransferStream = _userService.getPendingAdminTransferStream();
  CurrentUserProvider? _currentUser;
  bool _leaving = false;

  String _userSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // Auto-pop admin panel if user is no longer Admin (role comes from the shared provider)
    _currentUser = context.read<CurrentUserProvider>();
    _currentUser!.addListener(_onCurrentUserChanged);
  }

  void _onCurrentUserChanged() {
    final user = _currentUser;
    if (user == null || !user.isLoaded || user.isAdmin || _leaving || !mounted) return;
    _leaving = true;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Admin ownership was transferred. You are now a Member.'),
        backgroundColor: Colors.orange,
      ),
    );
  }

  @override
  void dispose() {
    _currentUser?.removeListener(_onCurrentUserChanged);
    _tabController.dispose();
    super.dispose();
  }

  // --- USER ROLE MANAGEMENT (Viewer <-> Member only) ---
  Future<void> _handleRoleChange(UserModel targetUser, String newRole) async {
    if (targetUser.role == newRole) return;

    if (targetUser.role == 'Admin') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Admin role cannot be changed directly. Use "Transfer Ownership".')),
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Role Change'),
        content: Text('Change ${targetUser.username}\'s role from ${targetUser.role} to $newRole?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await runSafeSave(
        context,
        () => _userService.updateUserRole(targetUser.uid, newRole),
        successMessage: '${targetUser.username} is now a $newRole',
      );
    }
  }

  // --- OWNERSHIP TRANSFER ---
  Future<void> _initiateOwnershipTransfer(UserModel targetUser) async {
    final me = context.read<CurrentUserProvider>();
    final myUid = me.uid;
    if (myUid == null) return;
    final currentUsername = me.username;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.workspace_premium, color: Colors.amber),
            SizedBox(width: 8),
            Text('Transfer Ownership'),
          ],
        ),
        content: Text(
          'Are you sure you want to transfer Admin ownership to ${targetUser.username}?\n\n'
          'An invitation will be sent to them. Once they accept, they will become the sole Admin and your role will automatically become Member.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
            child: const Text('Send Transfer Request'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await runSafeSave(
        context,
        () => _userService.initiateAdminTransfer(
          fromUid: myUid,
          fromUsername: currentUsername,
          toUid: targetUser.uid,
          toUsername: targetUser.username,
        ),
        successMessage: 'Transfer invitation sent to ${targetUser.username}!',
      );
    }
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'Admin':
        return Colors.deepPurple;
      case 'Member':
        return Colors.blue;
      case 'Viewer':
      default:
        return Colors.grey;
    }
  }

  int _getRoleRank(String role) {
    switch (role) {
      case 'Admin':
        return 1;
      case 'Member':
        return 2;
      case 'Viewer':
      default:
        return 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Management'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.people_alt_outlined), text: 'Users'),
            Tab(icon: Icon(Icons.delete_outline), text: 'Trash'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUsersTab(),
          const TrashTab(),
        ],
      ),
    );
  }

  // --- 1. USERS TAB ---
  Widget _buildUsersTab() {
    return StreamBuilder<List<UserModel>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error loading users: ${snapshot.error}'));
        }

        final allUsers = snapshot.data ?? [];

        // Sort: Admin -> Member -> Viewer, then by DOJ ascending (oldest first)
        allUsers.sort((a, b) {
          final rankA = _getRoleRank(a.role);
          final rankB = _getRoleRank(b.role);
          if (rankA != rankB) {
            return rankA.compareTo(rankB);
          }
          return a.createdAt.compareTo(b.createdAt);
        });

        final filteredUsers = allUsers.where((u) {
          final query = _userSearchQuery.toLowerCase();
          return u.username.toLowerCase().contains(query) || u.email.toLowerCase().contains(query);
        }).toList();

        return Column(
          children: [
            // Search field
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search users by name or email...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onChanged: (val) {
                  setState(() {
                    _userSearchQuery = val;
                  });
                },
              ),
            ),

            // User count chip bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: Row(
                children: [
                  Text(
                    'Total Users: ${allUsers.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  _buildCountBadge('Admins', allUsers.where((u) => u.role == 'Admin').length, Colors.deepPurple),
                  const SizedBox(width: 8),
                  _buildCountBadge('Members', allUsers.where((u) => u.role == 'Member').length, Colors.blue),
                  const SizedBox(width: 8),
                  _buildCountBadge('Viewers', allUsers.where((u) => u.role == 'Viewer').length, Colors.grey),
                ],
              ),
            ),

            const Divider(),

            // Pending Transfer Banner
            StreamBuilder<AdminTransferModel?>(
              stream: _pendingTransferStream,
              builder: (context, transferSnap) {
                final transfer = transferSnap.data;
                if (transfer == null) return const SizedBox.shrink();

                return Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.shade700),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_top, color: Colors.amber, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Transfer pending to ${transfer.toUsername}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.amber.shade200,
                          ),
                        ),
                      ),
                      OnlineOnly(child: TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => runSafeSave(
                          context,
                          () => _userService.cancelAdminTransfer(),
                          successMessage: 'Ownership transfer cancelled.',
                        ),
                        child: const Text('Cancel', style: TextStyle(color: Colors.redAccent)),
                      )),
                    ],
                  ),
                );
              },
            ),

            // Users list
            Expanded(
              child: filteredUsers.isEmpty
                  ? Center(
                      child: Text(
                        _userSearchQuery.isEmpty ? 'No users found.' : 'No users match "$_userSearchQuery"',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: filteredUsers.length,
                      itemBuilder: (context, index) {
                        final user = filteredUsers[index];
                        final isAdmin = user.role == 'Admin';
                        final isMember = user.role == 'Member';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: _getRoleColor(user.role).withOpacity(0.2),
                              child: Text(
                                user.username.isNotEmpty ? user.username[0].toUpperCase() : 'U',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _getRoleColor(user.role),
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    user.username,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isAdmin) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.workspace_premium, size: 16, color: Colors.amber),
                                ],
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(user.email, style: const TextStyle(fontSize: 12)),
                                Text(
                                  'Joined: ${DateFormat.yMMMd().format(user.createdAt)}',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isAdmin)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.deepPurple.withOpacity(0.2),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.deepPurple),
                                    ),
                                    child: const Text(
                                      'Owner / Admin',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.deepPurple,
                                      ),
                                    ),
                                  )
                                else OnlineOnly(child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  if (isMember)
                                    IconButton(
                                      icon: Icon(Icons.workspace_premium_outlined, color: Colors.amber.shade700, size: 22),
                                      tooltip: 'Transfer Admin Ownership',
                                      onPressed: () => _initiateOwnershipTransfer(user),
                                    ),
                                  DropdownButtonHideUnderline(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getRoleColor(user.role).withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: _getRoleColor(user.role).withOpacity(0.4)),
                                      ),
                                      child: DropdownButton<String>(
                                        value: user.role,
                                        isDense: true,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: _getRoleColor(user.role),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: 'Viewer', child: Text('Viewer')),
                                          DropdownMenuItem(value: 'Member', child: Text('Member')),
                                        ],
                                        onChanged: (newRole) {
                                          if (newRole != null) {
                                            _handleRoleChange(user, newRole);
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ])),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCountBadge(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$count $label',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
