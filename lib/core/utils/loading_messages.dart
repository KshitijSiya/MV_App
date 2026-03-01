// lib/core/utils/loading_messages.dart
import 'dart:math';
import 'package:flutter/material.dart';

class LoadingMessages {
  static final List<String> _messages = [
    'Crunching numbers...',
    'Syncing with the MV database...',
    'Fetching your funds...',
    'One moment, checking the vault...',
  ];

  /// Returns a random loading message
  static String getRandom() {
    return _messages[Random().nextInt(_messages.length)];
  }
}

/// A loading widget that displays a random message
class LoadingIndicator extends StatelessWidget {
  const LoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            LoadingMessages.getRandom(),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey,
                ),
          ),
        ],
      ),
    );
  }
}
