import 'dart:math';

import '../../quran/domain/quran_models.dart';
import '../../quran/domain/quran_text.dart';
import '../../../services/misbar_recitation_service.dart';
import '../domain/memorization_models.dart';
import 'daily_review_plan.dart';
import 'quiz_generator_service.dart';

/// سؤال مراجعة يومي واحد: سؤال اختيار من متعدد مع الخطأ المصدر له.
class DailyReviewQuestion {
  const DailyReviewQuestion({
    required this.question,
    this.mistakeId,
  });

  final QuizQuestion question;

  /// معرّف الخطأ في [MistakesStore] إن كان السؤال مبنياً عليه،
  /// وإلا null (سؤال تعبئة عام من سور ضعيفة).
  final String? mistakeId;
}

/// يبني الاختبار اليومي من الأخطاء المستحقة (تكرار متباعد).
///
/// الأولوية: الأخطاء المستحقة أولاً — سؤال «كلمة ناقصة» على آية الخطأ
/// نفسه بخيارات ذكية من [MisbarRecitationService] — ثم تعبئة العدد
/// بأسئلة عامة من سور الأخطاء عبر [QuizGeneratorService]
/// (أكمل الآية، الآية السابقة، في أي سورة).
/// كل شيء محلي وبدون إنترنت.
class DailyReviewService {
  DailyReviewService._();

  static final Random _random = Random();

  static List<DailyReviewQuestion> buildQuestions({
    required QuranData quranData,
    required List<HifzMistake> dueMistakes,
    int count = 10,
  }) {
    final questions = <DailyReviewQuestion>[];
    final usedAyahNumbers = <int>{};

    // 1. سؤال لكل خطأ مستحق: الكلمة الناقصة في آية الخطأ نفسها.
    for (final mistake in dueMistakes) {
      if (questions.length >= count) break;
      final built = _questionForMistake(quranData, mistake);
      if (built != null && usedAyahNumbers.add(_ayahKey(mistake))) {
        questions.add(built);
      }
    }

    // 2. تعبئة بأسئلة عامة من سور الأخطاء (أو كل السور إن لم توجد أخطاء).
    if (questions.length < count) {
      final surahNumbers = dueMistakes.map((m) => m.surahId).toSet().toList();
      final filler = QuizGeneratorService.generateQuiz(
        quranData: quranData,
        targetSurahNumbers:
            surahNumbers.isEmpty ? List.generate(114, (i) => i + 1) : surahNumbers,
        count: (count - questions.length) * 2,
      );
      for (final q in filler) {
        if (questions.length >= count) break;
        if (usedAyahNumbers.contains(q.ayahNumber)) continue;
        usedAyahNumbers.add(q.ayahNumber);
        questions.add(DailyReviewQuestion(question: q));
      }
    }

    questions.shuffle(_random);
    return questions;
  }

  static int _ayahKey(HifzMistake mistake) =>
      mistake.surahId * 1000 + mistake.ayahNumber;

  /// سؤال «كلمة ناقصة» على آية خطأ: إخفاء الكلمة المتعثرة،
  /// وخيارات ذكية (الصحيحة + 3 مشتتات) من نص السورة.
  static DailyReviewQuestion? _questionForMistake(
    QuranData quranData,
    HifzMistake mistake,
  ) {
    Surah surah;
    try {
      surah = quranData.surah(mistake.surahId);
    } catch (_) {
      return null;
    }
    if (mistake.ayahNumber < 1 ||
        mistake.ayahNumber > surah.ayahs.length) {
      return null;
    }
    final ayah = surah.ayahs[mistake.ayahNumber - 1];
    final words = ayah.text.trim().split(RegExp(r'\s+'));
    if (mistake.wordIndex < 0 || mistake.wordIndex >= words.length) {
      return null;
    }

    final targetWord = words[mistake.wordIndex];
    final masked = List<String>.from(words);
    masked[mistake.wordIndex] = '﴿ ... ﴾';

    final options = MisbarRecitationService.instance.generateOptions(
      targetWord: targetWord,
      surah: surah,
      pageAyahs: quranData.pages[ayah.page] ?? [ayah],
      quranData: quranData,
    );

    return DailyReviewQuestion(
      mistakeId: mistake.id,
      question: QuizQuestion(
        type: QuizType.missingWord,
        prompt: 'قال تعالى:\n«${masked.join(' ')}»',
        surahName: surah.name,
        ayahNumber: ayah.numberInSurah,
        page: ayah.page,
        options: options
            .map((o) => QuizOption(text: o.word, isCorrect: o.isCorrect))
            .toList(),
        explanation:
            'الكلمة الصحيحة هي: "$targetWord" في الآية (${toArabicDigits(ayah.numberInSurah)}) من ${surah.name}.',
      ),
    );
  }

  /// يحوّل أخطاء [MistakesStore] إلى مرشحي خطة المراجعة اليومية.
  static List<ReviewCandidate> toCandidates(List<HifzMistake> mistakes) {
    return mistakes
        .map((m) => ReviewCandidate(
              mistakeId: m.id,
              surahId: m.surahId,
              ayahNumber: m.ayahNumber,
              page: m.page,
              wordIndex: m.wordIndex,
              wordText: m.wordText,
              consecutiveCorrect: m.consecutiveCorrect,
              nextReviewAt: m.nextReviewAt,
            ))
        .toList();
  }
}
