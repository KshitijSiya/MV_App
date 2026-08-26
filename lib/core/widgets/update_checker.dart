// lib/core/widgets/update_checker.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/update_service.dart';

class UpdateChecker extends StatefulWidget {
  final Widget child;

  const UpdateChecker({super.key, required this.child});

  @override
  State<UpdateChecker> createState() => _UpdateCheckerState();
}

class _UpdateCheckerState extends State<UpdateChecker> {
  final UpdateService _updateService = UpdateService();
  bool _isLoading = true;
  UpdateState _updateState = UpdateState.noUpdate;
  AppUpdateConfig? _config;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final state = await _updateService.checkForUpdates();
    if (state != UpdateState.noUpdate) {
      _config = await _updateService.getUpdateConfig();
    }
    
    if (mounted) {
      setState(() {
        _updateState = state;
        _isLoading = false;
      });

      // Show soft update dialog if needed
      if (_updateState == UpdateState.softUpdate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showSoftUpdateDialog();
        });
      }
    }
  }

  void _showSoftUpdateDialog() {
    if (_config == null) return;
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Available'),
        content: Text(_config!.updateMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _launchUpdateUrl();
            },
            child: const Text('Update Now'),
          ),
        ],
      ),
    );
  }

  void _launchUpdateUrl() async {
    if (_config == null || _config!.updateUrl.isEmpty) return;
    final uri = Uri.parse(_config!.updateUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_updateState == UpdateState.hardUpdate) {
      return Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.system_update, size: 80, color: Colors.redAccent),
              const SizedBox(height: 24),
              const Text(
                'Update Required',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                _config?.updateMessage ?? 'A mandatory update is required to continue using this app.',
                style: const TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _launchUpdateUrl,
                icon: const Icon(Icons.download),
                label: const Text('Download Update'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.all(16),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Normal app flow
    return widget.child;
  }
}
