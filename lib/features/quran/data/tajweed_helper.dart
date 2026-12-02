import 'package:flutter/material.dart';

class TajweedRule {
  const TajweedRule({
    required this.title,
    required this.ruleType,
    required this.description,
    required this.color,
    required this.examples,
  });

  final String title;
  final String ruleType;
  final String description;
  final Color color;
  final List<String> examples;
}

class TajweedHelper {
  TajweedHelper._();

  /// Analyzes the Ayah text and extracts the applicable Tajweed rules.
  static List<TajweedRule> analyzeAyah(String ayahText) {
    final rules = <TajweedRule>[];

    // 1. القلقلة (قطب جد)
    final qalqalahLetters = ['ق', 'ط', 'ب', 'ج', 'د'];
    final foundQalqalah = <String>[];
    for (final char in qalqalahLetters) {
      if (ayahText.contains(char)) {
        foundQalqalah.add(char);
      }
    }
    if (foundQalqalah.isNotEmpty) {
      rules.add(TajweedRule(
        title: 'القلقلة (قطب جد)',
        ruleType: 'قلقلة',
        description: 'اضطراب الصوت عند النطق بالحرف ساكناً حتى يُسمع له نبرة قوية.',
        color: const Color(0xFF2E7D32),
        examples: foundQalqalah.take(4).toList(),
      ));
    }

    // 2. الغنة المشددة (النون والميم المشددتان)
    if (ayahText.contains('نّ') || ayahText.contains('مّ') || ayahText.contains('إنّ') || ayahText.contains('أنّ') || ayahText.contains('ثمّ')) {
      rules.add(const TajweedRule(
        title: 'الغنة المشددة',
        ruleType: 'غنة',
        description: 'وجوب الغنة بمقدار حركتين عند النطق بالنون أو الميم المشددة.',
        color: Color(0xFFC5A059),
        examples: ['نّ', 'مّ'],
      ));
    }

    // 3. أحكام المدود (المد المتصل والمنفصل واللازم)
    if (ayahText.contains('آ') || ayahText.contains('ـٰ') || ayahText.contains('~') || ayahText.contains('ٓ') || ayahText.contains('ءَا') || ayahText.contains('جَآءَ')) {
      rules.add(const TajweedRule(
        title: 'أحكام المد (متصل / منفصل)',
        ruleType: 'مد',
        description: 'إطالة الصوت بحرف من حروف المد (الألف، الواو، الياء) عند ملاقاة همز أو سكون.',
        color: Color(0xFFC62828),
        examples: ['مد متصل (٤-٥ حركات)', 'مد منفصل (٢-٤ حركات)'],
      ));
    }

    // 4. الإقلاب (النون الساكنة أو التنوين قبل الباء)
    if (ayahText.contains('ۢ') || ayahText.contains('ن ب') || ayahText.contains('مِن بَعْدِ') || ayahText.contains('أَنۢبِئْهُم')) {
      rules.add(const TajweedRule(
        title: 'الإقلاب',
        ruleType: 'إقلاب',
        description: 'قلب النون الساكنة أو التنوين ميماً مخفاة بغنة عند ملاقاة حرف الباء.',
        color: Color(0xFF6A1B9A),
        examples: ['مۢ', 'ن ب'],
      ));
    }

    // 5. الإخفاء الحقيقي والإدغام
    rules.add(const TajweedRule(
      title: 'النون الساكنة والتنوين (إدغام وإخفاء)',
      ruleType: 'إدغام وإخفاء',
      description: 'الإدغام في حروف (يرملون) بغنة وبغير غنة، والإخفاء الحقيقي في باقي الحروف الخمسة عشر.',
      color: Color(0xFF1565C0),
      examples: ['يرملون (إدغام)', 'صف ذا ثنا... (إخفاء)'],
    ));

    return rules;
  }
}
