// lib/core/widgets/online_only.dart

import 'package:flutter/material.dart';
import 'package:mv_app/core/providers/connectivity_provider.dart';
import 'package:provider/provider.dart';

/// Tooltip shown on write buttons while offline (CONVENTIONS §3).
const String kNeedsInternetTooltip = 'Needs internet';

/// True while the app is offline. Use it for `enabled:` on menu items, which
/// can't be wrapped in [OnlineOnly].
bool isOfflineOf(BuildContext context) =>
    context.select<ConnectivityProvider, bool>((c) => c.isOffline);

/// Wraps an add / edit / delete / settle / lock control (button, FAB, menu
/// button, checkbox). While offline it is greyed out, can't be tapped, and
/// shows "Needs internet" on long-press or hover (T05, CONVENTIONS §3).
///
/// Saves are also checked in `runSafeSave`; this is only the UI side.
class OnlineOnly extends StatelessWidget {
  const OnlineOnly({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isOfflineOf(context)) return child;
    return Tooltip(
      message: kNeedsInternetTooltip,
      // AbsorbPointer (not IgnorePointer) so the Tooltip still gets the press.
      child: AbsorbPointer(
        child: Opacity(opacity: 0.38, child: child),
      ),
    );
  }
}
