import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/core/utils/firestore_time.dart';
import 'package:mv_app/features/finance/utils/festival_lock.dart';

/// Values of `deleteReason` on receipts and collections (T09, D22).
class DeleteReason {
  DeleteReason._();

  /// Deleted on its own: listed in Trash; stays deleted when its festival is restored.
  static const individual = 'individual';

  /// Deleted along with its festival: not listed on its own; comes back with the festival.
  static const festival = 'festival';
}

class FestivalModel {
  final String id;
  final String name;
  final int year;
  final String type; // 'simple' or 'advanced'

  /// Old hidden fields (D17): no longer written, only read from old festivals.
  /// Nothing uses them; null for festivals created from v3.9.
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isDeleted;
  final String createdBy;
  final DateTime createdAt;
  final String iconName;
  final bool isPinned;

  /// Last add/edit/delete/restore inside the festival (D26); null for old festivals.
  final DateTime? lastActivityAt;

  /// Set while the festival is in Trash (T09). [deletedBy] is a username.
  final DateTime? deletedAt;
  final String? deletedBy;

  /// Locked by the Admin (T10, D25). An auto-lock is not stored: use
  /// [isEffectivelyLocked]. [lockedBy] is a username.
  final bool isLocked;
  final DateTime? lockedAt;
  final String? lockedBy;

  /// Last unlock by the Admin: restarts the 30-day inactivity clock (D26).
  final DateTime? unlockedAt;

  FestivalModel({
    required this.id,
    required this.name,
    required this.year,
    required this.type,
    this.startDate,
    this.endDate,
    this.isDeleted = false,
    required this.createdBy,
    required this.createdAt,
    this.iconName = 'event',
    this.isPinned = false,
    this.lastActivityAt,
    this.deletedAt,
    this.deletedBy,
    this.isLocked = false,
    this.lockedAt,
    this.lockedBy,
    this.unlockedAt,
  });

  /// Locked by the Admin, or auto-locked after 30 days with no activity
  /// (T10, D26). The one place screens ask; services use [isFestivalDataLocked].
  bool isEffectivelyLocked([DateTime? now]) => isFestivalLocked(
        isLocked: isLocked,
        createdAt: createdAt,
        lastActivityAt: lastActivityAt,
        unlockedAt: unlockedAt,
        now: now,
      );

  /// Fields for a new festival. Times come from the server (CONVENTIONS §6).
  Map<String, dynamic> toCreateMap() {
    return {
      'id': id,
      'name': name,
      'nameLower': nameLowerOf(name),
      'year': year,
      'type': type,
      'isDeleted': isDeleted,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'lastActivityAt': FieldValue.serverTimestamp(),
      'iconName': iconName,
      'isPinned': isPinned,
    };
  }

  /// The stored `nameLower` field (T08): used to find same-name festivals in
  /// other years with a server-side query.
  static String nameLowerOf(String name) => name.trim().toLowerCase();

  factory FestivalModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FestivalModel(
      id: doc.id,
      name: data['name'] ?? '',
      year: data['year'] ?? 0,
      type: data['type'] ?? 'simple',
      startDate: readTimeOrNull(data['startDate']),
      endDate: readTimeOrNull(data['endDate']),
      isDeleted: data['isDeleted'] ?? false,
      createdBy: data['createdBy'] ?? '',
      createdAt: readTime(data['createdAt']),
      iconName: data['iconName'] ?? 'event',
      isPinned: data['isPinned'] ?? false,
      lastActivityAt: readTimeOrNull(data['lastActivityAt']),
      deletedAt: readTimeOrNull(data['deletedAt']),
      deletedBy: data['deletedBy'] as String?,
      isLocked: data['isLocked'] == true,
      lockedAt: readTimeOrNull(data['lockedAt']),
      lockedBy: data['lockedBy'] as String?,
      unlockedAt: readTimeOrNull(data['unlockedAt']),
    );
  }

  static IconData getIconData(String? icon) {
    switch (icon) {
      // Ganpati
      case 'ganpati':
      case 'temple':
      case 'idol':
        return Icons.temple_hindu;
      case 'ganpati_celebration':
        return Icons.diversity_3;

      // Diwali
      case 'diwali':
      case 'diya':
      case 'light':
        return Icons.lightbulb;
      case 'diwali_lantern':
        return Icons.flare;

      // Holi
      case 'holi':
      case 'colors':
        return Icons.color_lens;
      case 'water_splash':
        return Icons.water_drop;

      // Kojagiri Pournima
      case 'kojagiri':
      case 'moon':
        return Icons.nights_stay;
      case 'milk_pot':
        return Icons.soup_kitchen;

      // Dahi Handi
      case 'dahihandi':
      case 'handi':
        return Icons.emoji_events;
      case 'pyramid':
        return Icons.groups_3;

      // Navratri / Garba
      case 'navratri':
      case 'garba':
      case 'music':
        return Icons.music_note;

      // General / Events
      case 'flag':
        return Icons.flag;
      case 'food':
      case 'feast':
        return Icons.restaurant;
      case 'sports':
        return Icons.sports_cricket;
      case 'star':
        return Icons.stars;
      case 'celebration':
      case 'event':
      default:
        return Icons.celebration;
    }
  }
}
