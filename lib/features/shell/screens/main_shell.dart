import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/screens/dashboard_screen.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final UserService _userService = UserService();
  final AuthService _authService = AuthService();
  bool _isPrompting = false;
  BuildContext? _dialogContext;

  @override
  void initState() {
    super.initState();
    // Silently sync existing registered usernames into the registry collection
    _authService.syncExistingUsernamesToRegistry();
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
                '👑 ${transfer.fromUsername} wants to transfer Admin ownership of MV Sync to you.\n\n'
                'If you accept, you will become the sole Admin and gain full control over society finances, user roles, and settings.',
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    _isPrompting = false;
                    _dialogContext = null;
                    await _userService.declineAdminTransfer();
                  },
                  child: const Text('Decline', style: TextStyle(color: Colors.grey)),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    _isPrompting = false;
                    _dialogContext = null;
                    try {
                      await _userService.acceptAdminTransfer(
                        newAdminUid: transfer.toUid,
                        oldAdminUid: transfer.fromUid,
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('🎉 Congratulations! You are now the Admin.'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(e.toString().replaceAll('Exception: ', '')),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Accept & Become Admin'),
                ),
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
    final currentUid = _authService.getCurrentUser()?.uid ?? '';

    return Scaffold(
      body: StreamBuilder<AdminTransferModel?>(
        stream: _userService.getPendingAdminTransferStream(),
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

