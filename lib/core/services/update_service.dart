// lib/core/services/update_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';

enum UpdateState {
  noUpdate,
  softUpdate, // User can dismiss
  hardUpdate, // User MUST update
}

class AppUpdateConfig {
  final String latestVersion;
  final String minRequiredVersion;
  final String updateMessage;
  final String updateUrl;

  AppUpdateConfig({
    required this.latestVersion,
    required this.minRequiredVersion,
    required this.updateMessage,
    required this.updateUrl,
  });

  factory AppUpdateConfig.fromMap(Map<String, dynamic> map) {
    return AppUpdateConfig(
      latestVersion: map['latest_version'] ?? '1.0.0',
      minRequiredVersion: map['min_required_version'] ?? '1.0.0',
      updateMessage: map['update_message'] ?? 'A new version is available. Please update to continue.',
      updateUrl: map['update_url'] ?? '',
    );
  }
}

class UpdateService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<AppUpdateConfig?> getUpdateConfig() async {
    try {
      final doc = await _firestore.collection('app_config').doc('settings').get();
      if (doc.exists && doc.data() != null) {
        return AppUpdateConfig.fromMap(doc.data()!);
      }
    } catch (e) {
      debugPrint('Error fetching update config: $e');
    }
    return null;
  }

  Future<UpdateState> checkForUpdates() async {
    final config = await getUpdateConfig();
    if (config == null) return UpdateState.noUpdate;

    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;

    final isHardUpdate = _isVersionLower(currentVersion, config.minRequiredVersion);
    if (isHardUpdate) {
      return UpdateState.hardUpdate;
    }

    final isSoftUpdate = _isVersionLower(currentVersion, config.latestVersion);
    if (isSoftUpdate) {
      return UpdateState.softUpdate;
    }

    return UpdateState.noUpdate;
  }

  // Returns true if v1 < v2
  bool _isVersionLower(String v1, String v2) {
    final v1Parts = v1.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final v2Parts = v2.split('.').map((p) => int.tryParse(p) ?? 0).toList();

    for (var i = 0; i < 3; i++) {
      final p1 = i < v1Parts.length ? v1Parts[i] : 0;
      final p2 = i < v2Parts.length ? v2Parts[i] : 0;
      if (p1 < p2) return true;
      if (p1 > p2) return false;
    }
    return false;
  }
}
