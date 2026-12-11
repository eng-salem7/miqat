import 'package:flutter/material.dart';

import 'package:miqat/features/quran/domain/quran_models.dart';

/// Status of Surah memorization in Module 1.
enum MemorizationStatus {
  unmemorized, // غير محفوظ
  reviewing,   // قيد المراجعة
  mastered;    // متقن

  String get label {
    switch (this) {
      case MemorizationStatus.mastered:
        return 'متقن';
      case MemorizationStatus.reviewing:
        return 'قيد المراجعة';
      case MemorizationStatus.unmemorized:
        return 'غير محفوظ';
    }
  }

  Color get color {
    switch (this) {
      case MemorizationStatus.mastered:
        return const Color(0xFF0B3D2E); // Emerald Green
      case MemorizationStatus.reviewing:
        return const Color(0xFFC5A059); // Warm Gold
      case MemorizationStatus.unmemorized:
        return const Color(0xFF9E9E9E); // Neutral Grey
    }
  }

  Color get lightColor {
    switch (this) {
      case MemorizationStatus.mastered:
        return const Color(0xFFE8F5E9);
      case MemorizationStatus.reviewing:
        return const Color(0xFFFFF8E1);
      case MemorizationStatus.unmemorized:
        return const Color(0xFFF5F5F5);
    }
  }

  IconData get icon {
    switch (this) {
      case MemorizationStatus.mastered:
        return Icons.check_circle_rounded;
      case MemorizationStatus.reviewing:
        return Icons.access_time_filled_rounded;
      case MemorizationStatus.unmemorized:
        return Icons.radio_button_unchecked_rounded;
    }
  }

  static MemorizationStatus fromString(String? value) {
    switch (value) {
      case 'mastered':
        return MemorizationStatus.mastered;
      case 'reviewing':
        return MemorizationStatus.reviewing;
      default:
        return MemorizationStatus.unmemorized;
    }
  }
}

/// نوع خطأ التسميع المسجل في سجل «أخطائي».
///
/// تُحفظ القيمة نصاً في JSON، وأي قيمة قديمة أو مفقودة تُقرأ
/// [HifzMistakeType.unknown] للحفاظ على توافق السجلات القديمة.
enum HifzMistakeType {
  unknown, // غير محدد (سجلات قديمة)
  substituted, // نُطقت كلمة مختلفة مكان الكلمة الصحيحة
  skipped, // قفز القارئ فوق الكلمة
  missing, // كلمة مفقودة لم تُنطق
  extra; // كلمة زائدة لا وجود لها في الموضع

  String get label {
    switch (this) {
      case HifzMistakeType.substituted:
        return 'كلمة مبدّلة';
      case HifzMistakeType.skipped:
        return 'كلمة متخطاة';
      case HifzMistakeType.missing:
        return 'كلمة مفقودة';
      case HifzMistakeType.extra:
        return 'كلمة زائدة';
      case HifzMistakeType.unknown:
        return 'خطأ تسميع';
    }
  }

  static HifzMistakeType fromString(String? value) {
    switch (value) {
      case 'substituted':
        return HifzMistakeType.substituted;
      case 'skipped':
        return HifzMistakeType.skipped;
      case 'missing':
        return HifzMistakeType.missing;
      case 'extra':
        return HifzMistakeType.extra;
      default:
        return HifzMistakeType.unknown;
    }
  }
}

/// Represents a single struggled word / recitation mistake in Module 2.
///
/// الحقول الجديدة كلها اختيارية مع قيم افتراضية، فالسجلات القديمة
/// (قبل إضافة التسميع بأسلوب مسبار) تُقرأ دون كسر.
///
/// التسجيل الصوتي للخطأ: يُحفظ الآن ملف صوتي حقيقي لجلسة التسميع
/// عبر HifzAudioRecorder (حزمة record) في [audioPath]، وهو مسار
/// ملف m4a محلي لجلسة كاملة يشترك فيه كل أخطاء تلك الجلسة.
/// مكتبة speech_to_text وحدها لا تتيح الوصول إلى التسجيل الخام،
/// لذلك يُسجَّل الصوت بالتوازي مع التعرف الصوتي؛ وإن تعذّر التسجيل
/// في جهاز ما (تعارض ميكروفون مثلاً) يبقى [audioPath] فارغاً
/// ويُحفظ النص كما سمعه الجهاز في [spokenText] بديلاً.
/// السجلات القديمة (قبل إضافة التسجيل) ليس لها audioPath وتُقرأ
/// دون كسر لأن الحقل اختياري مع قيمة افتراضية ''.
class HifzMistake {
  final String id;
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final int page;
  final int wordIndex;
  final String wordText;
  final DateTime timestamp;

  /// نوع الخطأ (مبدّلة / متخطاة / مفقودة / زائدة).
  final HifzMistakeType type;

  /// الكلمة كما سمعها التعرف الصوتي (من دون تشكيل)، أو '' إن لم تُسجَّل.
  final String spokenText;

  /// ملاحظة تجويد آلية متعلقة بالكلمة، أو ''.
  /// آلية وتقديرية وقد تخطئ، ولا تغني عن معلّم متقن.
  final String tajweedNote;

  /// مسار ملف التسجيل الصوتي لجلسة التسميع (m4a محلي)، أو '' إن لم
  /// يُسجَّل صوت في تلك الجلسة. قد تشترك عدة أخطاء في الملف نفسه.
  final String audioPath;

  /// مسافة ليفنشتاين بين الكلمة المنطوقة والكلمة المتوقعة بعد
  /// التطبيع — للكلمات المبدّلة فقط، وnull لغيرها. مسافة 1–2
  /// تعني استبدالاً قريب النطق (غالباً خطأ سماع من محرك
  /// التعرف)، ومسافة أكبر تعني كلمة مختلفة تماماً.
  final int? editDistance;

  /// عدد الإجابات الصحيحة المتتالية على هذا الخطأ في المراجعة.
  /// عند 3 يُتقن الخطأ ويزول من السجل (بأسلوب مسبار).
  final int consecutiveCorrect;

  /// موعد المراجعة القادمة (تكرار متباعد)، أو null إن لم يُجدول.
  final DateTime? nextReviewAt;

  /// آخر مرة رُوجع فيها هذا الخطأ.
  final DateTime? lastReviewedAt;

  const HifzMistake({
    required this.id,
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.wordIndex,
    required this.wordText,
    required this.timestamp,
    this.type = HifzMistakeType.unknown,
    this.spokenText = '',
    this.tajweedNote = '',
    this.audioPath = '',
    this.editDistance,
    this.consecutiveCorrect = 0,
    this.nextReviewAt,
    this.lastReviewedAt,
  });

  /// نسخة جديدة من الخطأ مع تعديل بعض الحقول (لتقدم المراجعة).
  HifzMistake copyWith({
    String? id,
    int? surahId,
    String? surahName,
    int? ayahNumber,
    int? page,
    int? wordIndex,
    String? wordText,
    DateTime? timestamp,
    HifzMistakeType? type,
    String? spokenText,
    String? tajweedNote,
    String? audioPath,
    int? editDistance,
    int? consecutiveCorrect,
    DateTime? nextReviewAt,
    DateTime? lastReviewedAt,
  }) {
    return HifzMistake(
      id: id ?? this.id,
      surahId: surahId ?? this.surahId,
      surahName: surahName ?? this.surahName,
      ayahNumber: ayahNumber ?? this.ayahNumber,
      page: page ?? this.page,
      wordIndex: wordIndex ?? this.wordIndex,
      wordText: wordText ?? this.wordText,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
      spokenText: spokenText ?? this.spokenText,
      tajweedNote: tajweedNote ?? this.tajweedNote,
      audioPath: audioPath ?? this.audioPath,
      editDistance: editDistance ?? this.editDistance,
      consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
      nextReviewAt: nextReviewAt ?? this.nextReviewAt,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'page': page,
        'wordIndex': wordIndex,
        'wordText': wordText,
        'timestamp': timestamp.toIso8601String(),
        'type': type.name,
        'spokenText': spokenText,
        'tajweedNote': tajweedNote,
        'audioPath': audioPath,
        'editDistance': editDistance,
        'consecutiveCorrect': consecutiveCorrect,
        'nextReviewAt': nextReviewAt?.toIso8601String(),
        'lastReviewedAt': lastReviewedAt?.toIso8601String(),
      };

  factory HifzMistake.fromJson(Map<String, dynamic> json) {
    DateTime? tryDate(String? value) =>
        value == null ? null : DateTime.tryParse(value);
    return HifzMistake(
      id: json['id'] as String? ?? '',
      surahId: json['surahId'] as int? ?? 1,
      surahName: json['surahName'] as String? ?? '',
      ayahNumber: json['ayahNumber'] as int? ?? 1,
      page: json['page'] as int? ?? 1,
      wordIndex: json['wordIndex'] as int? ?? 0,
      wordText: json['wordText'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      type: HifzMistakeType.fromString(json['type'] as String?),
      spokenText: json['spokenText'] as String? ?? '',
      tajweedNote: json['tajweedNote'] as String? ?? '',
      audioPath: json['audioPath'] as String? ?? '',
      editDistance: json['editDistance'] as int?,
      consecutiveCorrect: json['consecutiveCorrect'] as int? ?? 0,
      nextReviewAt: tryDate(json['nextReviewAt'] as String?),
      lastReviewedAt: tryDate(json['lastReviewedAt'] as String?),
    );
  }
}

/// Types of Quiz Questions for Module 3 (Smart Offline Quran Quiz Generator).
///
/// الأنواع الأربعة الأولى اختيار من متعدد كلاسيكي؛ الأنواع الستة
/// الجديدة وُسّعت في ديسمبر 2026 بطلب سالم: «اقرأ من … إلى …»
/// تسميع صوتي، و«رتّب الآيات» ترتيب تفاعلي، وبقيتها اختيار من متعدد.
/// (حُذف نوع «كم عدد آيات السورة؟» في ديسمبر 2026 بطلب سالم،
/// وحُذف نوع «ما رقم هذه الآية؟» في ديسمبر 2026 بطلبه أيضاً.)
enum QuizType {
  nextAyah, // أكمل الآية (Next Ayah)
  prevAyah, // الآية السابقة (Previous Ayah)
  identifySurah, // في أي سورة؟ (Identify Surah)
  missingWord, // الكلمة الناقصة (Fill in the missing word)
  recitePassage, // اقرأ من قوله تعالى … إلى قوله تعالى … (voice recitation)
  completeAyah, // أكمل الآية (complete the ayah text)
  orderAyahs, // رتّب الآيات (order shuffled ayahs)
  wordSurah, // في أي سورة وردت هذه الكلمة؟ (which surah has this word)
  surahOpening; // ما السورة التي تبدأ بقوله تعالى …؟ (surah by its opening)

  String get title {
    switch (this) {
      case QuizType.nextAyah:
        return 'أكمل الآية التالية';
      case QuizType.prevAyah:
        return 'ما هي الآية السابقة؟';
      case QuizType.identifySurah:
        return 'في أي سورة؟';
      case QuizType.missingWord:
        return 'اختر الكلمة الناقصة';
      case QuizType.recitePassage:
        return 'اقرأ من قوله تعالى… إلى قوله تعالى…';
      case QuizType.completeAyah:
        return 'أكمل الآية';
      case QuizType.orderAyahs:
        return 'رتّب الآيات';
      case QuizType.wordSurah:
        return 'في أي سورة وردت هذه الكلمة؟';
      case QuizType.surahOpening:
        return 'ما السورة التي تبدأ بـ…؟';
    }
  }

  IconData get icon {
    switch (this) {
      case QuizType.nextAyah:
        return Icons.arrow_forward_rounded;
      case QuizType.prevAyah:
        return Icons.arrow_back_rounded;
      case QuizType.identifySurah:
        return Icons.menu_book_rounded;
      case QuizType.missingWord:
        return Icons.spellcheck_rounded;
      case QuizType.recitePassage:
        return Icons.mic_rounded;
      case QuizType.completeAyah:
        return Icons.more_horiz_rounded;
      case QuizType.orderAyahs:
        return Icons.reorder_rounded;
      case QuizType.wordSurah:
        return Icons.search_rounded;
      case QuizType.surahOpening:
        return Icons.auto_stories_rounded;
    }
  }

  /// true للأنواع التفاعلية غير الاختيار من متعدد (التسميع والترتيب)،
  /// وتعرض شاشة الاختبار لها واجهة خاصة بدل بطاقات الخيارات.
  bool get isInteractive =>
      this == QuizType.recitePassage || this == QuizType.orderAyahs;
}

/// An option in a multiple-choice question.
class QuizOption {
  final String text;
  final bool isCorrect;

  const QuizOption({
    required this.text,
    required this.isCorrect,
  });
}

/// Represents a generated quiz question.
class QuizQuestion {
  final QuizType type;
  final String prompt;
  final String surahName;
  final int ayahNumber;
  final int page;
  final List<QuizOption> options;
  final String? explanation;

  /// آيات المقطع المراد تسميعه (لنوع [QuizType.recitePassage] فقط)،
  /// بالترتيب، أو null لغيره.
  final List<Ayah>? passageAyahs;

  /// الآيات المخلوطة المراد ترتيبها (لنوع [QuizType.orderAyahs]
  /// فقط)، بترتيب عشوائي، أو null لغيره.
  final List<Ayah>? orderAyahs;

  const QuizQuestion({
    required this.type,
    required this.prompt,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.options,
    this.explanation,
    this.passageAyahs,
    this.orderAyahs,
  });
}
