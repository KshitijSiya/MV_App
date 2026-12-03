// lib/core/widgets/async_action_button.dart

import 'package:flutter/material.dart';

/// A dialog/action button that runs an async [onPressed], shows a small
/// spinner and stays disabled until it finishes (CONVENTIONS §2:
/// "dialogs disable their buttons while saving").
///
/// Pair it with `runSafeSave` and close the dialog only when the save
/// returned true.
class AsyncActionButton extends StatefulWidget {
  const AsyncActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style,
    this.filled = false,
  });

  final String label;

  /// Null disables the button.
  final Future<void> Function()? onPressed;
  final ButtonStyle? style;

  /// Use a FilledButton instead of a TextButton.
  final bool filled;

  @override
  State<AsyncActionButton> createState() => _AsyncActionButtonState();
}

class _AsyncActionButtonState extends State<AsyncActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = (_busy || widget.onPressed == null) ? null : _run;
    final child = _busy
        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(widget.label);
    if (widget.filled) {
      return FilledButton(style: widget.style, onPressed: onPressed, child: child);
    }
    return TextButton(style: widget.style, onPressed: onPressed, child: child);
  }
}
