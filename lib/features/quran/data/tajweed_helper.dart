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

  /// إخلاء مسؤولية موحّد: كل القواعد هنا استدلال حرفي آلي من النص
  /// نفسه، وتقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن.
  static const String disclaimer =
      'ملاحظات التجويد آلية وتقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن.';

  /// Analyzes the Ayah text and extracts the applicable Tajweed rules.
  ///
  /// ملاحظة عن البيانات: ملف assets/data/tajweed.json ليس ملف قواعد
  /// تجويد، بل نسخة ثانية من نص القرآن بإملاء مختلف، لذلك لا تُقرأ
  /// منه قواعد؛ القواعد هنا مستنتجة من حروف الآية نفسها فقط.
  /// وكانت القاعدة الخامسة (إدغام وإخفاء) تُضاف لكل آية دون شرط،
  /// فأصبحت مشروطة بوجود نون ساكنة أو تنوين فعلاً في النص.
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
    if (ayahText.contains('ۢ') || _hasNunBefore(ayahText, const {'ب'})) {
      rules.add(const TajweedRule(
        title: 'الإقلاب',
        ruleType: 'إقلاب',
        description: 'قلب النون الساكنة أو التنوين ميماً مخفاة بغنة عند ملاقاة حرف الباء. (ملاحظة تقديرية)',
        color: Color(0xFF6A1B9A),
        examples: ['مۢ', 'ن ب'],
      ));
    }

    // 5. الإدغام: نون ساكنة أو تنوين قبل حرف من «يرملون» — مشروطة
    // بوجود النون فعلاً في النص (كانت تُضاف لكل آية دون شرط).
    if (_hasNunBefore(
        ayahText, const {'ي', 'ر', 'م', 'ل', 'و', 'ن'})) {
      rules.add(const TajweedRule(
        title: 'الإدغام (يرملون)',
        ruleType: 'إدغام',
        description: 'إدغام النون الساكنة أو التنوين في حرف من «يرملون»: بغنة مع ي/ن/م/و، وبلا غنة مع ل/ر. (ملاحظة تقديرية)',
        color: Color(0xFF1565C0),
        examples: ['يرملون (إدغام)'],
      ));
    }

    // 6. الإخفاء الحقيقي: نون ساكنة أو تنوين قبل حرف من حروف
    // الإخفاء الخمسة عشر — مشروطة بوجود النون فعلاً.
    if (_hasNunBefore(ayahText, const {
      'ص', 'ذ', 'ث', 'ك', 'ج', 'ش', 'ق', 'س', 'د', 'ط', 'ز', 'ف', 'ت',
      'ض', 'ظ',
    })) {
      rules.add(const TajweedRule(
        title: 'الإخفاء الحقيقي',
        ruleType: 'إخفاء',
        description: 'إخفاء النون الساكنة أو التنوين بغنة عند ملاقاة حرف من حروف الإخفاء الخمسة عشر. (ملاحظة تقديرية)',
        color: Color(0xFF0D47A1),
        examples: ['صف ذا ثنا... (إخفاء)'],
      ));
    }

    return rules;
  }

  /// هل توجد نون ساكنة (نْ) أو تنوين متبوعة بحرف من [letters] في
  /// النص؟ تُفحص داخل الكلمة وعبر حدود الكلمات (تُحذف المسافات
  /// أولاً، فـ«مِنْ قَبْلُ» تصبح «مِنْقَبْلُ» وتُطابَق).
  static bool _hasNunBefore(String text, Set<String> letters) {
    final compact = text.replaceAll(RegExp(r'\s+'), '');
    for (final letter in letters) {
      if (compact.contains('نْ$letter') ||
          compact.contains('ً$letter') ||
          compact.contains('ٌ$letter') ||
          compact.contains('ٍ$letter')) {
        return true;
      }
    }
    return false;
  }
}
