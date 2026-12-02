import 'package:flutter/material.dart';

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

/// Represents a single struggled word / recitation mistake in Module 2.
class HifzMistake {
  final String id;
  final int surahId;
  final String surahName;
  final int ayahNumber;
  final int page;
  final int wordIndex;
  final String wordText;
  final DateTime timestamp;

  const HifzMistake({
    required this.id,
    required this.surahId,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.wordIndex,
    required this.wordText,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'surahId': surahId,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
        'page': page,
        'wordIndex': wordIndex,
        'wordText': wordText,
        'timestamp': timestamp.toIso8601String(),
      };

  factory HifzMistake.fromJson(Map<String, dynamic> json) => HifzMistake(
        id: json['id'] as String? ?? '',
        surahId: json['surahId'] as int? ?? 1,
        surahName: json['surahName'] as String? ?? '',
        ayahNumber: json['ayahNumber'] as int? ?? 1,
        page: json['page'] as int? ?? 1,
        wordIndex: json['wordIndex'] as int? ?? 0,
        wordText: json['wordText'] as String? ?? '',
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Types of Quiz Questions for Module 3 (Smart Offline Quran Quiz Generator).
enum QuizType {
  nextAyah,       // أكمل الآية (Next Ayah)
  prevAyah,       // الآية السابقة (Previous Ayah)
  identifySurah,  // في أي سورة؟ (Identify Surah)
  missingWord;    // الكلمة الناقصة (Fill in the missing word)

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
    }
  }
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

  const QuizQuestion({
    required this.type,
    required this.prompt,
    required this.surahName,
    required this.ayahNumber,
    required this.page,
    required this.options,
    this.explanation,
  });
}
