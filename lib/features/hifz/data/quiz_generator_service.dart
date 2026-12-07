import 'dart:math';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'arabic_normalizer.dart';

/// Dynamic Offline Quran Quiz Generator (Module 3).
/// Generates 4 distinct types of multiple-choice questions from the local Quran dataset.
class QuizGeneratorService {
  QuizGeneratorService._();

  static final Random _random = Random();

  /// Generates a randomized list of [count] questions based on the selected [surahNumbers] scope.
  static List<QuizQuestion> generateQuiz({
    required QuranData quranData,
    required List<int> targetSurahNumbers,
    required int count,
  }) {
    if (targetSurahNumbers.isEmpty) {
      targetSurahNumbers = List.generate(114, (i) => i + 1);
    }

    // Collect all candidate ayahs from the chosen Surahs
    final List<Ayah> candidateAyahs = [];
    for (final sNum in targetSurahNumbers) {
      final s = quranData.surah(sNum);
      candidateAyahs.addAll(s.ayahs);
    }

    if (candidateAyahs.isEmpty) return [];

    // All available ayahs in the entire Quran for distractors
    final List<Ayah> allQuranAyahs = [];
    for (final s in quranData.surahs) {
      allQuranAyahs.addAll(s.ayahs);
    }

    final List<QuizQuestion> questions = [];
    final types = QuizType.values;
    final Set<int> usedAyahNumbers = {};

    int attempts = 0;
    while (questions.length < count && attempts < count * 8) {
      attempts++;
      final ayah = candidateAyahs[_random.nextInt(candidateAyahs.length)];
      if (usedAyahNumbers.contains(ayah.number)) continue;

      final surah = quranData.surah(ayah.surahNumber);
      final type = types[_random.nextInt(types.length)];

      QuizQuestion? q;
      switch (type) {
        case QuizType.nextAyah:
          q = _generateNextAyahQuestion(ayah, surah, candidateAyahs, allQuranAyahs);
          break;
        case QuizType.prevAyah:
          q = _generatePrevAyahQuestion(ayah, surah, candidateAyahs, allQuranAyahs);
          break;
        case QuizType.identifySurah:
          q = _generateIdentifySurahQuestion(ayah, surah, quranData);
          break;
        case QuizType.missingWord:
          q = _generateMissingWordQuestion(ayah, surah, candidateAyahs);
          break;
      }

      if (q != null) {
        questions.add(q);
        usedAyahNumbers.add(ayah.number);
      }
    }

    return questions;
  }

  /// 1. أكمل الآية التالية (Next Ayah)
  static QuizQuestion? _generateNextAyahQuestion(
    Ayah ayah,
    Surah surah,
    List<Ayah> scopeAyahs,
    List<Ayah> allAyahs,
  ) {
    if (ayah.numberInSurah >= surah.ayahs.length) return null;

    final nextAyah = surah.ayahs[ayah.numberInSurah]; // next ayah (0-indexed list)
    final correctText = nextAyah.text.trim();

    // Pick 3 distractors
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 30) {
      tries++;
      final candidate = allAyahs[_random.nextInt(allAyahs.length)];
      final text = candidate.text.trim();
      if (candidate.number != nextAyah.number && text != correctText && text.isNotEmpty) {
        distractors.add(text);
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: correctText, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.nextAyah,
      prompt: 'قال تعالى:\n«${ayah.text}»',
      surahName: surah.name,
      ayahNumber: nextAyah.numberInSurah,
      page: nextAyah.page,
      options: options,
      explanation: 'الآية التالية من ${surah.name} هي الآية رقم (${toArabicDigits(nextAyah.numberInSurah)}).',
    );
  }

  /// 2. ما هي الآية السابقة؟ (Previous Ayah)
  static QuizQuestion? _generatePrevAyahQuestion(
    Ayah ayah,
    Surah surah,
    List<Ayah> scopeAyahs,
    List<Ayah> allAyahs,
  ) {
    if (ayah.numberInSurah <= 1) return null;

    final prevAyah = surah.ayahs[ayah.numberInSurah - 2];
    final correctText = prevAyah.text.trim();

    // Pick 3 distractors
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 30) {
      tries++;
      final candidate = allAyahs[_random.nextInt(allAyahs.length)];
      final text = candidate.text.trim();
      if (candidate.number != prevAyah.number && text != correctText && text.isNotEmpty) {
        distractors.add(text);
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: correctText, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.prevAyah,
      prompt: 'ما هي الآية السابقة لقوله تعالى:\n«${ayah.text}»؟',
      surahName: surah.name,
      ayahNumber: prevAyah.numberInSurah,
      page: prevAyah.page,
      options: options,
      explanation: 'الآية السابقة من ${surah.name} هي الآية رقم (${toArabicDigits(prevAyah.numberInSurah)}).',
    );
  }

  /// 3. في أي سورة؟ (Identify Surah)
  static QuizQuestion? _generateIdentifySurahQuestion(
    Ayah ayah,
    Surah surah,
    QuranData quranData,
  ) {
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 30) {
      tries++;
      final randomSurah = quranData.surahs[_random.nextInt(quranData.surahs.length)];
      if (randomSurah.number != surah.number) {
        distractors.add(randomSurah.name);
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: surah.name, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.identifySurah,
      prompt: 'في أي سورة ورد قوله تعالى:\n«${ayah.text}»؟',
      surahName: surah.name,
      ayahNumber: ayah.numberInSurah,
      page: ayah.page,
      options: options,
      explanation: 'هذه الآية الكريمة هي الآية رقم (${toArabicDigits(ayah.numberInSurah)}) من ${surah.name}.',
    );
  }

  /// 4. الكلمة الناقصة (Missing Word)
  static QuizQuestion? _generateMissingWordQuestion(
    Ayah ayah,
    Surah surah,
    List<Ayah> scopeAyahs,
  ) {
    final words = ayah.text.trim().split(RegExp(r'\s+'));
    if (words.length < 4) return null;

    // Pick a word not on the edges if possible
    int wordIdx = 1 + _random.nextInt(words.length - 2);
    final correctWord = words[wordIdx];
    final cleanCorrect = ArabicNormalizer.stripTashkeel(correctWord);

    // Prompt with masked word
    final maskedWords = List<String>.from(words);
    maskedWords[wordIdx] = '﴿ ... ﴾';
    final prompt = 'قال تعالى:\n«${maskedWords.join(' ')}»';

    // Pick 3 distractors from other words in the Quran
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 40) {
      tries++;
      final otherAyah = scopeAyahs[_random.nextInt(scopeAyahs.length)];
      final otherWords = otherAyah.text.split(RegExp(r'\s+'));
      if (otherWords.isNotEmpty) {
        final w = otherWords[_random.nextInt(otherWords.length)];
        final cleanW = ArabicNormalizer.stripTashkeel(w);
        if (cleanW != cleanCorrect && cleanW.length >= 3 && !cleanW.contains('﴿') && !cleanW.contains('﴾')) {
          distractors.add(w);
        }
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: correctWord, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.missingWord,
      prompt: prompt,
      surahName: surah.name,
      ayahNumber: ayah.numberInSurah,
      page: ayah.page,
      options: options,
      explanation: 'الكلمة الصحيحة هي: "$correctWord" في الآية (${toArabicDigits(ayah.numberInSurah)}) من ${surah.name}.',
    );
  }
}
