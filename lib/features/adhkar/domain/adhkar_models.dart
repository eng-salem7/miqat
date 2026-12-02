import 'package:flutter/material.dart';

class AdhkarCategoryItem {
  const AdhkarCategoryItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    this.badge,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final String? badge;
}

class DetailedDhikr {
  const DetailedDhikr({
    required this.id,
    required this.categoryId,
    required this.text,
    required this.target,
    this.virtue = '',
    this.reference = '',
  });

  final String id;
  final String categoryId;
  final String text;
  final int target;

  /// فضل الذكر وثوابه
  final String virtue;

  /// مخرج الحديث أو مصدر الذكر
  final String reference;
}
