import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class FestivalModel {
  final String id;
  final String name;
  final int year;
  final String type; // 'simple' or 'advanced'
  final DateTime startDate;
  final DateTime endDate;
  final bool isDeleted;
  final String createdBy;
  final DateTime createdAt;
  final String iconName;
  final bool isPinned;

  FestivalModel({
    required this.id,
    required this.name,
    required this.year,
    required this.type,
    required this.startDate,
    required this.endDate,
    this.isDeleted = false,
    required this.createdBy,
    required this.createdAt,
    this.iconName = 'event',
    this.isPinned = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'year': year,
      'type': type,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'isDeleted': isDeleted,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'iconName': iconName,
      'isPinned': isPinned,
    };
  }

  factory FestivalModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FestivalModel(
      id: doc.id,
      name: data['name'] ?? '',
      year: data['year'] ?? 0,
      type: data['type'] ?? 'simple',
      startDate: data['startDate'] != null
          ? (data['startDate'] as Timestamp).toDate()
          : DateTime.now(),
      endDate: data['endDate'] != null
          ? (data['endDate'] as Timestamp).toDate()
          : DateTime.now().add(const Duration(days: 7)),
      isDeleted: data['isDeleted'] ?? false,
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
      iconName: data['iconName'] ?? 'event',
      isPinned: data['isPinned'] ?? false,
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
