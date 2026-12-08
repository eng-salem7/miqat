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

    // فهرس كلمة -> سور (للنوع «في أي سورة وردت هذه الكلمة؟»):
    // يُبنى مرة واحدة لكل توليد، فتُختار كلمة مميزة لا ترد إلا في
    // سورة أو سور قليلة، وتُستبعد السور الحاوية لها من المشتتات.
    final Map<String, Set<int>> wordToSurahs = {};
    for (final a in allQuranAyahs) {
      for (final w in a.normalizedText.split(RegExp(r'\s+'))) {
        if (w.isEmpty) continue;
        (wordToSurahs[w] ??= <int>{}).add(a.surahNumber);
      }
    }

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
        case QuizType.recitePassage:
          q = _generateRecitePassageQuestion(ayah, surah);
          break;
        case QuizType.completeAyah:
          q = _generateCompleteAyahQuestion(ayah, surah, allQuranAyahs);
          break;
        case QuizType.orderAyahs:
          q = _generateOrderAyahsQuestion(ayah, surah);
          break;
        case QuizType.ayahNumber:
          q = _generateAyahNumberQuestion(ayah, surah);
          break;
        case QuizType.surahAyahCount:
          q = _generateSurahAyahCountQuestion(surah, quranData);
          break;
        case QuizType.wordSurah:
          q = _generateWordSurahQuestion(ayah, surah, quranData, wordToSurahs);
          break;
        case QuizType.surahOpening:
          q = _generateSurahOpeningQuestion(surah, quranData);
          break;
      }

      if (q != null) {
        questions.add(q);
        // الأسئلة متعددة الآيات (المقطع والترتيب) تحجز كل آياتها
        // حتى لا تتكرر آية في سؤالين.
        if (q.passageAyahs != null) {
          usedAyahNumbers.addAll(q.passageAyahs!.map((a) => a.number));
        } else if (q.orderAyahs != null) {
          usedAyahNumbers.addAll(q.orderAyahs!.map((a) => a.number));
        } else {
          usedAyahNumbers.add(ayah.number);
        }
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

  /// 5. اقرأ من قوله تعالى … إلى قوله تعالى … (تسميع صوتي لمقطع).
  ///
  /// مقطع من 3 آيات متتالية من السورة نفسها (بحد أقصى 70 كلمة
  /// حتى يكون في متناول جلسة تسميع واحدة). يُعرض نص الآية الأولى
  /// والآية الأخيرة فقط، ويُقرأ المقطع كاملاً من الحفظ؛ والتحقق
  /// في الشاشة بمحرك التسميع نفسه ([RecitationEngine]).
  /// نص الآيات هنا نظيف من البسملة أصلاً (تفصل عند قراءة البيانات).
  static QuizQuestion? _generateRecitePassageQuestion(
    Ayah ayah,
    Surah surah,
  ) {
    if (surah.ayahs.length < 3) return null;

    var start = ayah.numberInSurah;
    if (start + 2 > surah.ayahs.length) start = surah.ayahs.length - 2;
    if (start < 1) return null;

    final passage = surah.ayahs.sublist(start - 1, start + 2);
    final wordCount = passage.fold<int>(
      0,
      (sum, a) => sum + a.text.trim().split(RegExp(r'\s+')).length,
    );
    if (wordCount > 70) return null;

    final first = passage.first;
    final last = passage.last;
    return QuizQuestion(
      type: QuizType.recitePassage,
      prompt: 'اقرأ من قوله تعالى:\n«${first.text}»\nإلى قوله تعالى:\n«${last.text}»',
      surahName: surah.name,
      ayahNumber: first.numberInSurah,
      page: first.page,
      options: const [],
      explanation:
          'المقطع من ${surah.name}: من الآية (${toArabicDigits(first.numberInSurah)}) إلى الآية (${toArabicDigits(last.numberInSurah)}).',
      passageAyahs: passage,
    );
  }

  /// 6. أكمل الآية (يُعرض أولها وتُختار تكملتها من خيارات).
  static QuizQuestion? _generateCompleteAyahQuestion(
    Ayah ayah,
    Surah surah,
    List<Ayah> allAyahs,
  ) {
    final words = ayah.text.trim().split(RegExp(r'\s+'));
    if (words.length < 6) return null;

    // نقطة القطع بعد كلمتين على الأقل، وتبقى كلمتان على الأقل.
    final splitAt = 2 + _random.nextInt(words.length - 3);
    final head = words.sublist(0, splitAt).join(' ');
    final correctTail = words.sublist(splitAt).join(' ');

    // مشتتات: نهايات آيات أخرى بنفس الطريقة.
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 40) {
      tries++;
      final other = allAyahs[_random.nextInt(allAyahs.length)];
      final otherWords = other.text.trim().split(RegExp(r'\s+'));
      if (otherWords.length < 6 || other.number == ayah.number) continue;
      final otherSplit = 2 + _random.nextInt(otherWords.length - 3);
      final tail = otherWords.sublist(otherSplit).join(' ');
      if (tail != correctTail && tail.isNotEmpty) distractors.add(tail);
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: correctTail, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.completeAyah,
      prompt: 'أكمل الآية:\n«$head …»',
      surahName: surah.name,
      ayahNumber: ayah.numberInSurah,
      page: ayah.page,
      options: options,
      explanation: 'تكملة الآية (${toArabicDigits(ayah.numberInSurah)}) من ${surah.name} هي: «$correctTail».',
    );
  }

  /// 7. رتّب الآيات (4 آيات متتالية مخلوطة من السورة نفسها).
  static QuizQuestion? _generateOrderAyahsQuestion(
    Ayah ayah,
    Surah surah,
  ) {
    if (surah.ayahs.length < 4) return null;

    var start = ayah.numberInSurah;
    if (start + 3 > surah.ayahs.length) start = surah.ayahs.length - 3;
    if (start < 1) return null;

    final group = surah.ayahs.sublist(start - 1, start + 3);
    final shuffled = List<Ayah>.from(group)..shuffle(_random);
    // خلط فعلي: إن بقي الترتيب صحيحاً بالصدفة أعد الخلط مرة.
    if (shuffled.every((a) => a.numberInSurah == group[shuffled.indexOf(a)].numberInSurah)) {
      shuffled.shuffle(_random);
    }

    return QuizQuestion(
      type: QuizType.orderAyahs,
      prompt: 'رتّب هذه الآيات من سورة ${surah.name} بالترتيب الصحيح:',
      surahName: surah.name,
      ayahNumber: group.first.numberInSurah,
      page: group.first.page,
      options: const [],
      explanation:
          'الترتيب الصحيح من ${surah.name}: من الآية (${toArabicDigits(group.first.numberInSurah)}) إلى الآية (${toArabicDigits(group.last.numberInSurah)}).',
      orderAyahs: shuffled,
    );
  }

  /// 8. ما رقم هذه الآية في سورتها؟
  static QuizQuestion? _generateAyahNumberQuestion(
    Ayah ayah,
    Surah surah,
  ) {
    if (surah.ayahs.length < 4) return null;

    final correct = ayah.numberInSurah;
    final distractors = <int>{};
    // مشتتات قريبة أولاً (±1، ±2، ±3)، ثم عشوائية داخل السورة.
    for (final d in [1, -1, 2, -2, 3, -3]) {
      if (distractors.length >= 3) break;
      final n = correct + d;
      if (n >= 1 && n <= surah.ayahs.length && n != correct) {
        distractors.add(n);
      }
    }
    int tries = 0;
    while (distractors.length < 3 && tries < 20) {
      tries++;
      final n = 1 + _random.nextInt(surah.ayahs.length);
      if (n != correct) distractors.add(n);
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: toArabicDigits(correct), isCorrect: true),
      ...distractors.map((d) => QuizOption(text: toArabicDigits(d), isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.ayahNumber,
      prompt: 'ما رقم هذه الآية في سورة ${surah.name}؟\n«${ayah.text}»',
      surahName: surah.name,
      ayahNumber: correct,
      page: ayah.page,
      options: options,
      explanation: 'هذه الآية هي الآية رقم (${toArabicDigits(correct)}) من ${surah.name}.',
    );
  }

  /// 9. كم عدد آيات سورة …؟
  static QuizQuestion? _generateSurahAyahCountQuestion(
    Surah surah,
    QuranData quranData,
  ) {
    final correct = surah.ayahs.length;
    final distractors = <int>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 30) {
      tries++;
      final other = quranData.surahs[_random.nextInt(quranData.surahs.length)];
      if (other.number != surah.number && other.ayahs.length != correct) {
        distractors.add(other.ayahs.length);
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: toArabicDigits(correct), isCorrect: true),
      ...distractors.map((d) => QuizOption(text: toArabicDigits(d), isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.surahAyahCount,
      prompt: 'كم عدد آيات سورة ${surah.name}؟',
      surahName: surah.name,
      ayahNumber: 1,
      page: surah.ayahs.first.page,
      options: options,
      explanation: 'عدد آيات سورة ${surah.name} هو (${toArabicDigits(correct)}) آية.',
    );
  }

  /// 10. في أي سورة وردت هذه الكلمة؟
  ///
  /// تُختار كلمة مميزة من الآية لا ترد إلا في سورة أو سور قليلة
  /// (من فهرس [wordToSurahs])، وتُستبعد السور الحاوية لها من
  /// المشتتات حتى لا يكون للسؤال إجابتان صحيحتان.
  static QuizQuestion? _generateWordSurahQuestion(
    Ayah ayah,
    Surah surah,
    QuranData quranData,
    Map<String, Set<int>> wordToSurahs,
  ) {
    final words = ayah.text.trim().split(RegExp(r'\s+'));
    if (words.length < 3) return null;

    String? chosenWord;
    Set<int>? chosenSurahs;
    final shuffledWords = List<String>.from(words)..shuffle(_random);
    for (final w in shuffledWords) {
      final clean = ArabicNormalizer.stripTashkeel(w);
      if (clean.length < 4) continue;
      // البحث بنفس تطبيع normalizedText الذي بُني منه الفهرس.
      final containing = wordToSurahs[normalizeArabic(w)];
      if (containing != null && containing.isNotEmpty && containing.length <= 3) {
        chosenWord = w;
        chosenSurahs = containing;
        break;
      }
    }
    if (chosenWord == null || chosenSurahs == null) return null;

    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 40) {
      tries++;
      final other = quranData.surahs[_random.nextInt(quranData.surahs.length)];
      if (other.number != surah.number && !chosenSurahs.contains(other.number)) {
        distractors.add(other.name);
      }
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: surah.name, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.wordSurah,
      prompt: 'في أي سورة وردت كلمة «$chosenWord»؟\n«${ayah.text}»',
      surahName: surah.name,
      ayahNumber: ayah.numberInSurah,
      page: ayah.page,
      options: options,
      explanation:
          'كلمة «$chosenWord» وردت في سورة ${surah.name}، في الآية (${toArabicDigits(ayah.numberInSurah)}).',
    );
  }

  /// 11. ما السورة التي تبدأ بقوله تعالى …؟
  static QuizQuestion? _generateSurahOpeningQuestion(
    Surah surah,
    QuranData quranData,
  ) {
    final first = surah.ayahs.first;
    final distractors = <String>{};
    int tries = 0;
    while (distractors.length < 3 && tries < 30) {
      tries++;
      final other = quranData.surahs[_random.nextInt(quranData.surahs.length)];
      if (other.number != surah.number) distractors.add(other.name);
    }

    if (distractors.length < 3) return null;

    final options = [
      QuizOption(text: surah.name, isCorrect: true),
      ...distractors.map((d) => QuizOption(text: d, isCorrect: false)),
    ]..shuffle(_random);

    return QuizQuestion(
      type: QuizType.surahOpening,
      prompt: 'ما السورة التي تبدأ بقوله تعالى:\n«${first.text}»؟',
      surahName: surah.name,
      ayahNumber: 1,
      page: first.page,
      options: options,
      explanation: 'السورة التي تبدأ بقوله تعالى «${first.text}» هي سورة ${surah.name}.',
    );
  }
}
