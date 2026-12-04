import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/screens/dashboard/dashboard_screen.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/admin/services/trash_maintenance.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final UserService _userService = UserService();
  // Created once, not in build() (CONVENTIONS §12, T08).
  late final Stream<AdminTransferModel?> _pendingTransferStream = _userService.getPendingAdminTransferStream();
  bool _isPrompting = false;
  BuildContext? _dialogContext;
  CurrentUserProvider? _currentUser;

  @override
  void initState() {
    super.initState();
    // The Admin's app runs the daily 30-day Trash purge in the background
    // (D24, T09). Members and Viewers never do.
    _currentUser = context.read<CurrentUserProvider>();
    _currentUser!.addListener(_maybeRunTrashMaintenance);
    _maybeRunTrashMaintenance();
  }

  void _maybeRunTrashMaintenance() {
    if (_currentUser?.isAdmin == true) TrashMaintenance.runIfDue();
  }

  @override
  void dispose() {
    _currentUser?.removeListener(_maybeRunTrashMaintenance);
    super.dispose();
  }

  void _checkAndShowTransferPrompt(AdminTransferModel transfer, String currentUid) {
    if (_isPrompting) return;
    if (transfer.toUid == currentUid) {
      _isPrompting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) {
            _dialogContext = ctx;
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.workspace_premium, color: Colors.amber, size: 28),
                  SizedBox(width: 8),
                  Text('Admin Ownership Offer'),
                ],
              ),
              content: Text(
                '${transfer.fromUsername} wants to transfer Admin ownership of MV Sync to you.\n\n'
                'If you accept, you will become the sole Admin and gain full control over society finances, user roles, and settings.',
              ),
              actions: [
                OnlineOnly(child: TextButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    _isPrompting = false;
                    _dialogContext = null;
                    await runSafeSave(context, () => _userService.declineAdminTransfer());
                  },
                  child: const Text('Decline', style: TextStyle(color: Colors.grey)),
                )),
                OnlineOnly(child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    _isPrompting = false;
                    _dialogContext = null;
                    if (!mounted) return;
                    await runSafeSave(
                      context,
                      () => _userService.acceptAdminTransfer(
                        newAdminUid: transfer.toUid,
                        oldAdminUid: transfer.fromUid,
                      ),
                      successMessage: 'Congratulations! You are now the Admin.',
                    );
                  },
                  child: const Text('Accept & Become Admin'),
                )),
              ],
            );
          },
        ).then((_) {
          _isPrompting = false;
          _dialogContext = null;
        });
      });
    }
  }

  void _dismissTransferPromptIfActive() {
    if (_isPrompting && _dialogContext != null) {
      if (Navigator.canPop(_dialogContext!)) {
        Navigator.pop(_dialogContext!);
      }
      _isPrompting = false;
      _dialogContext = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The Admin ownership transfer offer was cancelled by the owner.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = context.select<CurrentUserProvider, String>((u) => u.uidOrEmpty);

    return Scaffold(
      body: StreamBuilder<AdminTransferModel?>(
        stream: _pendingTransferStream,
        builder: (context, snapshot) {
          final transfer = snapshot.data;
          if (transfer != null && currentUid.isNotEmpty) {
            _checkAndShowTransferPrompt(transfer, currentUid);
          } else if (transfer == null && _isPrompting) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _dismissTransferPromptIfActive();
            });
          }
          return const DashboardScreen();
        },
      ),
    );
  }
}

