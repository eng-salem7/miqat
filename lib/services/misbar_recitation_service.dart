import 'dart:math';

import '../features/hifz/data/arabic_normalizer.dart';
import '../features/hifz/data/mistakes_store.dart';
import '../features/hifz/domain/memorization_models.dart';
import '../features/quran/domain/quran_models.dart';

/// Single option in the Misbar word-completion quiz.
class MisbarOptionItem {
  final String word;
  final String normalized;
  final bool isCorrect;

  const MisbarOptionItem({
    required this.word,
    required this.normalized,
    required this.isCorrect,
  });
}

/// A question testing the next hidden word in the Quran text.
class MisbarQuestion {
  final Ayah ayah;
  final Surah surah;
  final int wordIndex;
  final String targetWord;
  final String normalizedTarget;
  final String wordKey;
  final String contextBefore;
  final List<MisbarOptionItem> options;
  final int correctIndex;

  const MisbarQuestion({
    required this.ayah,
    required this.surah,
    required this.wordIndex,
    required this.targetWord,
    required this.normalizedTarget,
    required this.wordKey,
    required this.contextBefore,
    required this.options,
    required this.correctIndex,
  });
}

/// 100% Offline service for "Misbar Word-Completion Mode" (نمط مسبار لاختيار الكلمة التالية).
/// Generates 4 smart Arabic word options locally from Quran text (from the same Surah or similar words),
/// provides instant feedback, and auto-logs struggled words to MistakesStore without internet access.
class MisbarRecitationService {
  MisbarRecitationService._();
  static final MisbarRecitationService instance = MisbarRecitationService._();

  final Random _random = Random();

  /// Curated Quranic vocabulary pool used as intelligent distractors
  /// when local Surah/page text does not have enough distinct words.
  static const List<String> _fallbackQuranicWords = [
    'الرَّحْمَٰنِ', 'الرَّحِيمِ', 'الْعَالَمِينَ', 'مَالِكِ', 'الصِّرَاطَ',
    'الْمُسْتَقِيمَ', 'الَّذِينَ', 'أَنْعَمْتَ', 'الْمَغْضُوبِ', 'الضَّالِّينَ',
    'الْكِتَابُ', 'الْمُتَّقِينَ', 'يُؤْمِنُونَ', 'بِالْغَيْبِ', 'يُقِيمُونَ',
    'الصَّلَاةَ', 'رَزَقْنَاهُمْ', 'يُنْفِقُونَ', 'أُنْزِلَ', 'إِلَيْكَ',
    'قَبْلِكَ', 'بِالْآخِرَةِ', 'يُوقِنُونَ', 'هُدًى', 'الْمُفْلِحُونَ',
    'كَفَرُوا', 'سَوَاءٌ', 'أَنْذَرْتَهُمْ', 'قُلُوبِهِمْ', 'سَمْعِهِمْ',
    'أَبْصَارِهِمْ', 'عَظِيمٌ', 'النَّاسِ', 'آمَنَّا', 'بِاللَّهِ',
    'الْيَوْمِ', 'الْآخِرِ', 'بِمُؤْمِنِينَ', 'يُخَادِعُونَ', 'أَنْفُسَهُمْ',
    'يَشْعُرُونَ', 'مَرَضٌ', 'فَزَادَهُمُ', 'أَلِيمٌ', 'يَكْذِبُونَ',
    'الْأَرْضِ', 'مُصْلِحُونَ', 'الْمُفْسِدُونَ', 'السُّفَهَاءُ', 'يَعْلَمُونَ',
    'لَقُوا', 'شَيَاطِينِهِمْ', 'مُسْتَهْزِئُونَ', 'يَمُدُّهُمْ', 'طُغْيَانِهِمْ',
    'اشْتَرَوُا', 'الضَّلَالَةَ', 'بِالْهُدَىٰ', 'تِجَارَتُهُمْ', 'مُهْتَدِينَ',
    'اسْتَوْقَدَ', 'نَارًا', 'أَضَاءَتْ', 'حَوْلَهُ', 'ظُلُمَاتٍ',
    'يُبْصِرُونَ', 'صُمٌّ', 'بُكْمٌ', 'عُمْيٌ', 'يَرْجِعُونَ',
    'صَيِّبٍ', 'السَّمَاءِ', 'رَعْدٌ', 'بَرْقٌ', 'أَصَابِعَهُمْ',
    'آذَانِهِمْ', 'الصَّوَاعِقِ', 'حَذَرَ', 'الْمَوْتِ', 'مُحِيطٌ',
    'يَخْطَفُ', 'مَشَوْا', 'أَظْلَمَ', 'قَامُوا', 'شَاءَ',
    'قَدِيرٌ', 'اعْبُدُوا', 'رَبَّكُمُ', 'خَلَقَكُمْ', 'تَتَّقُونَ',
    'فِرَاشًا', 'بِنَاءً', 'وَأَنْزَلَ', 'الثَّمَرَاتِ', 'رِزْقًا',
    'أَنْدَادًا', 'فَأْتُوا', 'بِسُورَةٍ', 'مِثْلِهِ', 'شُهَدَاءَكُمْ',
    'صَادِقِينَ', 'فَاتَّقُوا', 'النَّارَ', 'وَقُودُهَا', 'الْحِجَارَةُ',
    'أُعِدَّتْ', 'لِلْكَافِرِينَ', 'وَبَشِّرِ', 'الصَّالِحَاتِ', 'جَنَّاتٍ',
    'تَجْرِي', 'الْأَنْهَارُ', 'أَزْوَاجٌ', 'مُطَهَّرَةٌ', 'خَالِدُونَ',
    'بَعُوضَةً', 'فَمَا', 'فَوْقَهَا', 'الْحَقُّ', 'يُضِلُّ',
    'الْفَاسِقِينَ', 'يَنْقُضُونَ', 'عَهْدَ', 'مِيثَاقِهِ', 'يَقْطَعُونَ',
    'يُفْسِدُونَ', 'الْخَاسِرُونَ', 'كَيْفَ', 'أَمْوَاتًا', 'فَأَحْيَاكُمْ',
    'يُمِيتُكُمْ', 'يُحْيِيكُمْ', 'تُرْجَعُونَ', 'جَمِيعًا', 'اسْتَوَىٰ',
    'سَبْعَ', 'سَمَاوَاتٍ', 'عَلِيمٌ', 'خَلِيفَةً', 'دِمَاءَ',
    'نُسَبِّحُ', 'بِحَمْدِكَ', 'نُقَدِّسُ', 'أَسْمَاءَ', 'عَرَضَهُمْ',
  ];

  /// Finds the next unrevealed word on the active page and creates a 4-option Misbar question.
  MisbarQuestion? getNextQuestion({
    required List<Ayah> pageAyahs,
    required Surah surah,
    required Set<String> revealedWordKeys,
    QuranData? quranData,
  }) {
    for (final ayah in pageAyahs) {
      final words = ayah.text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      for (int i = 0; i < words.length; i++) {
        final key = '${ayah.number}_$i';
        if (!revealedWordKeys.contains(key)) {
          final target = words[i].trim();
          final normTarget = ArabicNormalizer.normalize(target);
          if (normTarget.isEmpty) continue;

          // Build context prefix: up to 4 previous words for reader awareness
          final startIdx = (i - 4) >= 0 ? (i - 4) : 0;
          final prefixWords = words.sublist(startIdx, i);
          final contextBefore = prefixWords.join(' ');

          // Generate 4 smart options locally
          final optionItems = generateOptions(
            targetWord: target,
            surah: surah,
            pageAyahs: pageAyahs,
            quranData: quranData,
          );

          final correctIdx = optionItems.indexWhere((o) => o.isCorrect);

          return MisbarQuestion(
            ayah: ayah,
            surah: surah,
            wordIndex: i,
            targetWord: target,
            normalizedTarget: normTarget,
            wordKey: key,
            contextBefore: contextBefore,
            options: optionItems,
            correctIndex: correctIdx,
          );
        }
      }
    }
    return null;
  }

  /// Creates a 4-option Misbar question for a specific target sequential word token.
  MisbarQuestion createQuestionForTargetWord({
    required Ayah ayah,
    required Surah surah,
    required int wordIndexInAyah,
    required String targetWord,
    required String contextBefore,
    required List<Ayah> pageAyahs,
    QuranData? quranData,
  }) {
    final normTarget = ArabicNormalizer.normalize(targetWord);
    final key = '${ayah.number}_$wordIndexInAyah';

    final optionItems = generateOptions(
      targetWord: targetWord,
      surah: surah,
      pageAyahs: pageAyahs,
      quranData: quranData,
    );

    final correctIdx = optionItems.indexWhere((o) => o.isCorrect);

    return MisbarQuestion(
      ayah: ayah,
      surah: surah,
      wordIndex: wordIndexInAyah,
      targetWord: targetWord,
      normalizedTarget: normTarget,
      wordKey: key,
      contextBefore: contextBefore,
      options: optionItems,
      correctIndex: correctIdx,
    );
  }

  /// Generates 4 smart options containing the correct target word and 3 plausible distractors.
  List<MisbarOptionItem> generateOptions({
    required String targetWord,
    required Surah surah,
    required List<Ayah> pageAyahs,
    QuranData? quranData,
  }) {
    final normTarget = ArabicNormalizer.normalize(targetWord);

    // 1. Collect candidate words from page, current Surah, and Quran fallback
    final candidates = <String>{};

    for (final a in pageAyahs) {
      final ws = a.text.split(RegExp(r'\s+'));
      for (final w in ws) {
        final cl = w.trim();
        if (cl.length >= 2) candidates.add(cl);
      }
    }

    for (final a in surah.ayahs) {
      final ws = a.text.split(RegExp(r'\s+'));
      for (final w in ws) {
        final cl = w.trim();
        if (cl.length >= 2) candidates.add(cl);
      }
    }

    candidates.addAll(_fallbackQuranicWords);

    // 2. Select 3 distractors matching target length, shape, or grammatical pattern
    final distractors = _selectSmartDistractors(targetWord, normTarget, candidates);

    // 3. Assemble and shuffle the 4 options
    final options = <MisbarOptionItem>[
      MisbarOptionItem(
        word: targetWord,
        normalized: normTarget,
        isCorrect: true,
      ),
      for (final d in distractors)
        MisbarOptionItem(
          word: d,
          normalized: ArabicNormalizer.normalize(d),
          isCorrect: false,
        ),
    ];

    options.shuffle(_random);
    return options;
  }

  List<String> _selectSmartDistractors(
    String targetWord,
    String normTarget,
    Set<String> candidatePool,
  ) {
    final filtered = candidatePool.where((w) {
      final norm = ArabicNormalizer.normalize(w);
      return norm != normTarget && norm.isNotEmpty && w.trim() != targetWord.trim();
    }).toList();

    // Sort candidates by closeness to the target word
    filtered.sort((a, b) {
      final normA = ArabicNormalizer.normalize(a);
      final normB = ArabicNormalizer.normalize(b);

      final diffLenA = (normA.length - normTarget.length).abs();
      final diffLenB = (normB.length - normTarget.length).abs();
      if (diffLenA != diffLenB) return diffLenA.compareTo(diffLenB);

      // Prefer same starting letter
      final firstA = normA.isNotEmpty && normTarget.isNotEmpty && normA[0] == normTarget[0];
      final firstB = normB.isNotEmpty && normTarget.isNotEmpty && normB[0] == normTarget[0];
      if (firstA && !firstB) return -1;
      if (!firstA && firstB) return 1;

      // Prefer same ending letter
      final lastA = normA.isNotEmpty && normTarget.isNotEmpty && normA[normA.length - 1] == normTarget[normTarget.length - 1];
      final lastB = normB.isNotEmpty && normTarget.isNotEmpty && normB[normB.length - 1] == normTarget[normTarget.length - 1];
      if (lastA && !lastB) return -1;
      if (!lastA && lastB) return 1;

      return 0;
    });

    final selected = <String>[];
    final selectedNorms = <String>{};

    for (final c in filtered) {
      final norm = ArabicNormalizer.normalize(c);
      if (!selectedNorms.contains(norm)) {
        selected.add(c);
        selectedNorms.add(norm);
        if (selected.length == 3) break;
      }
    }

    int i = 0;
    while (selected.length < 3 && i < _fallbackQuranicWords.length) {
      final fb = _fallbackQuranicWords[i++];
      final norm = ArabicNormalizer.normalize(fb);
      if (norm != normTarget && !selectedNorms.contains(norm)) {
        selected.add(fb);
        selectedNorms.add(norm);
      }
    }

    return selected;
  }

  /// Evaluates the user's selected option.
  /// If incorrect, automatically saves the mistake to MistakesStore for offline review.
  Future<bool> submitAnswer({
    required MisbarQuestion question,
    required MisbarOptionItem selectedOption,
  }) async {
    if (selectedOption.isCorrect) {
      return true;
    }

    // Auto-record the mistake in local MistakesStore
    try {
      final mistake = HifzMistake(
        id: '${question.ayah.number}_${question.wordIndex}_${DateTime.now().millisecondsSinceEpoch}',
        surahId: question.surah.number,
        surahName: question.surah.name,
        ayahNumber: question.ayah.numberInSurah,
        page: question.ayah.page,
        wordIndex: question.wordIndex,
        wordText: question.targetWord,
        timestamp: DateTime.now(),
      );
      await MistakesStore.instance.addMistake(mistake);
    } catch (_) {}

    return false;
  }
}
