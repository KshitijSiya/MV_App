import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final UserService _userService = UserService();
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  StreamSubscription<String>? _roleSubscription;

  String _userSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // Auto-pop admin panel if user is no longer Admin
    _roleSubscription = _authService.getUserRoleStream().listen((role) {
      if (role != 'Admin' && mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Admin ownership was transferred. You are now a Member.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _roleSubscription?.cancel();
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
      try {
        await _userService.updateUserRole(targetUser.uid, newRole);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${targetUser.username} is now a $newRole'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to update role: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // --- OWNERSHIP TRANSFER ---
  Future<void> _initiateOwnershipTransfer(UserModel targetUser) async {
    final currentUser = _authService.getCurrentUser();
    if (currentUser == null) return;
    final currentUsername = await _userService.getUsernameByUid(currentUser.uid);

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
      try {
        await _userService.initiateAdminTransfer(
          fromUid: currentUser.uid,
          fromUsername: currentUsername,
          toUid: targetUser.uid,
          toUsername: targetUser.username,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Transfer invitation sent to ${targetUser.username}!'),
              backgroundColor: Colors.amber.shade900,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to initiate transfer: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // --- TRASH RESTORE ---
  Future<void> _restoreBill(FestivalBillModel bill) async {
    final currentUser = _authService.getCurrentUser();
    final currentUsername = await _userService.getUsernameByUid(currentUser?.uid ?? '');

    try {
      await _financeService.restoreFestivalBill(
        festivalId: bill.festivalId,
        billId: bill.id,
        restoredBy: currentUser?.uid ?? '',
        restoredByUsername: currentUsername,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Restored "${bill.title}" to active records'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to restore receipt: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- TRASH PERMANENT DELETE ---
  Future<void> _permanentlyDeleteBill(FestivalBillModel bill) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Forever?'),
        content: Text('Are you sure you want to permanently delete "${bill.title}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _financeService.permanentlyDeleteFestivalBill(
          festivalId: bill.festivalId,
          billId: bill.id,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Permanently deleted "${bill.title}"'),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete receipt: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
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

  final Map<String, String> _festivalNameCache = {};

  Future<String> _getFestivalName(String festivalId) async {
    if (_festivalNameCache.containsKey(festivalId)) {
      return _festivalNameCache[festivalId]!;
    }
    try {
      final doc = await FirebaseFirestore.instance.collection('festivals').doc(festivalId).get();
      final name = doc.data()?['name'] ?? 'Festival';
      _festivalNameCache[festivalId] = name;
      return name;
    } catch (_) {
      return 'Festival';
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
            Tab(icon: Icon(Icons.delete_outline), text: 'Trash Bin'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUsersTab(),
          _buildTrashTab(),
        ],
      ),
    );
  }

  // --- 1. USERS TAB ---
  Widget _buildUsersTab() {
    return StreamBuilder<List<UserModel>>(
      stream: _userService.getAllUsersStream(),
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
              stream: _userService.getPendingAdminTransferStream(),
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
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () async {
                          await _userService.cancelAdminTransfer();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Ownership transfer cancelled.')),
                            );
                          }
                        },
                        child: const Text('Cancel', style: TextStyle(color: Colors.redAccent)),
                      ),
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
                                  const Text('👑', style: TextStyle(fontSize: 14)),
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
                                else ...[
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
                                ],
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

  // --- 2. TRASH BIN TAB ---
  Widget _buildTrashTab() {
    return StreamBuilder<List<FestivalBillModel>>(
      stream: _financeService.getAllDeletedFestivalBillsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error loading deleted receipts: ${snapshot.error}'));
        }

        final deletedBills = snapshot.data ?? [];

        if (deletedBills.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.delete_outline, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 16),
                Text(
                  'Trash Bin is empty',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 8),
                Text(
                  'Soft-deleted receipts will appear here for review.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: deletedBills.length,
          itemBuilder: (context, index) {
            final bill = deletedBills[index];
            final deletedDateStr = bill.deletedAt != null
                ? DateFormat.yMMMd().add_jm().format(bill.deletedAt!)
                : DateFormat.yMMMd().format(bill.updatedAt);

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            bill.title,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Text(
                          _currencyFormat.format(bill.totalAmount),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FutureBuilder<String>(
                      future: _getFestivalName(bill.festivalId),
                      builder: (context, festSnap) {
                        final festName = festSnap.data ?? 'Festival';
                        return Text(
                          '$festName (${bill.year}) • Deleted by: ${bill.deletedBy ?? 'Committee Member'} • $deletedDateStr',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        );
                      },
                    ),
                    if (bill.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        bill.description,
                        style: const TextStyle(fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _restoreBill(bill),
                          icon: const Icon(Icons.restore, size: 18, color: Colors.green),
                          label: const Text('Restore', style: TextStyle(color: Colors.green)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.green),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () => _permanentlyDeleteBill(bill),
                          icon: const Icon(Icons.delete_forever, size: 18),
                          label: const Text('Delete Forever'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.red,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
