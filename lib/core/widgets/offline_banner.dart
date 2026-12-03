// lib/core/widgets/offline_banner.dart

import 'package:flutter/material.dart';
import 'package:mv_app/core/providers/connectivity_provider.dart';
import 'package:provider/provider.dart';

/// Slim banner across the top of the app while offline (T05, CONVENTIONS §3).
///
/// Placed once in `MaterialApp.builder` (main.dart), so it shows above every
/// screen. When it's visible it takes the status-bar padding itself, and the
/// screens below it get none, so app bars don't add a second gap.
class OfflineBannerFrame extends StatelessWidget {
  const OfflineBannerFrame({super.key, required this.child});

  final Widget child;

  static const String message =
      'Offline — showing saved data. Adding and editing need internet.';

  @override
  Widget build(BuildContext context) {
    final offline = context.select<ConnectivityProvider, bool>((c) => c.isOffline);
    if (!offline) return child;

    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: scheme.errorContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.cloud_off, size: 16, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}
