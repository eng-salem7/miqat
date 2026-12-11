import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

void main() {
  group('RecitationEngine', () {
    const ayah1 = Ayah(
      number: 1,
      numberInSurah: 1,
      surahNumber: 1,
      text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      normalizedText: 'بسم الله الرحمن الرحيم',
      juz: 1,
      page: 1,
    );
    const ayah2 = Ayah(
      number: 2,
      numberInSurah: 2,
      surahNumber: 1,
      text: 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
      normalizedText: 'الحمد لله رب العالمين',
      juz: 1,
      page: 1,
    );

    test('buildTokens splits ayahs into words in order', () {
      final tokens = RecitationEngine.buildTokens([ayah1, ayah2]);
      expect(tokens.length, 8);
      expect(tokens.first.rawWord, 'بِسْمِ');
      expect(tokens.first.normalizedWord, 'بسم');
      expect(tokens[4].ayahNumber, 2);
      expect(tokens[4].rawWord, 'الْحَمْدُ');
    });

    test('align advances on correct words', () {
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله'],
      );
      expect(result.correctCount, 2);
      expect(result.nextIndex, 2);
      expect(result.extraSpokenWords, isEmpty);
    });

    test('align detects skipped words when reciter jumps ahead', () {
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الرحمن'],
      );
      expect(result.correctCount, 2);
      expect(result.skippedCount, 1);
      expect(result.results[1].isSkipped, isTrue);
      expect(result.results[1].token.normalizedWord, 'الله');
      expect(result.nextIndex, 3);
    });

    test('align detects a substituted word', () {
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'العالمين'],
      );
      expect(result.correctCount, 1);
      expect(result.substitutedCount, 1);
      expect(result.results[1].spokenWord, 'العالمين');
      expect(result.results[1].errorType,
          RecitationErrorType.substituted);
      expect(result.nextIndex, 2);
    });

    test('align reports trailing unmatched words as extra', () {
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله', 'الرحمن', 'الرحيم', 'زيادة'],
      );
      expect(result.correctCount, 4);
      expect(result.extraSpokenWords, ['زيادة']);
      expect(result.nextIndex, 4);
    });

    test('spoken word matches Uthmani token with dagger alif', () {
      const ayah = Ayah(
        number: 2,
        numberInSurah: 2,
        surahNumber: 1,
        text: '\u0671\u0644\u0652\u062d\u064e\u0645\u0652\u062f\u064f \u0644\u0650\u0644\u064e\u0651\u0647\u0650 \u0631\u064e\u0628\u0650\u0651 \u0671\u0644\u0652\u0639\u0670\u0644\u0645\u064a\u0646\u064e',
        normalizedText: '',
        juz: 1,
        page: 1,
      );
      final tokens = RecitationEngine.buildTokens([ayah]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['الحمد', 'لله', 'رب', 'العالمين'],
      );
      expect(result.correctCount, 4);
      expect(result.nextIndex, 4);
    });

    test('wordsMatch tolerates the definite article and prefixes', () {
      expect(RecitationEngine.wordsMatch('الرحمن', 'الرحمن'), isTrue);
      expect(RecitationEngine.wordsMatch('رحمن', 'الرحمن'), isTrue);
      expect(RecitationEngine.wordsMatch('والرحمن', 'الرحمن'), isTrue);
      expect(RecitationEngine.wordsMatch('الله', 'الرحمن'), isFalse);
    });

    test('tajweedNoteForWord notes shadda ghunnah and qalqalah', () {
      expect(RecitationEngine.tajweedNoteForWord('إِن\u0651\u064E'),
          contains('غنة'));
      expect(RecitationEngine.tajweedNoteForWord('قَدْ'),
          contains('قلقلة'));
      expect(RecitationEngine.tajweedNoteForWord('الْحَمْدُ'), isNull);
    });

    test('lookahead window is 5: reciter may skip four words', () {
      expect(RecitationEngine.lookaheadWindow, 5);
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الرحيم'],
      );
      // بسم صحيحة، ثم قفز فوق الله/الرحمن... الرحيم هي الكلمة الرابعة.
      expect(result.correctCount, 2);
      expect(result.skippedCount, 2);
      expect(result.nextIndex, 4);
    });

    test('low confidence marks substitution uncertain, not final', () {
      final tokens = RecitationEngine.buildTokens([ayah1]);
      final uncertain = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'العالمين'],
        confidence: 0.2,
        isFinal: false,
      );
      expect(uncertain.substitutedCount, 1);
      expect(uncertain.uncertainCount, 1);
      expect(uncertain.results[1].uncertain, isTrue);
      // النتيجة النهائية بالثقة نفسها تُعتمد، والثقة العالية أو
      // الغائبة لا تُعلَّم غير مؤكدة.
      final finalLow = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'العالمين'],
        confidence: 0.2,
        isFinal: true,
      );
      expect(finalLow.uncertainCount, 0);
      final high = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'العالمين'],
        confidence: 0.9,
        isFinal: false,
      );
      expect(high.uncertainCount, 0);
      expect(RecitationEngine.isConfidentEnough(null, isFinal: false),
          isTrue);
      expect(RecitationEngine.isConfidentEnough(0.2, isFinal: false),
          isFalse);
      expect(RecitationEngine.isConfidentEnough(0.2, isFinal: true),
          isTrue);
    });

    test('Uthmani الصلوة matches spoken الصلاة in alignment', () {
      const ayah = Ayah(
        number: 9,
        numberInSurah: 3,
        surahNumber: 2,
        text: 'ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ',
        normalizedText: '',
        juz: 1,
        page: 2,
      );
      final tokens = RecitationEngine.buildTokens([ayah]);
      final spoken = RecitationEngine.normalizeSpoken(
          'الذين يؤمنون بالغيب ويقيمون الصلاة');
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: spoken,
      );
      expect(result.correctCount, 5);
      expect(result.substitutedCount, 0);
      expect(result.nextIndex, 5);
    });

    test('tajweed notes cover idgham, ikhfa and iqlab', () {
      expect(RecitationEngine.tajweedNoteForWord('ٱلدُّنْيَا'),
          contains('إدغام'));
      expect(RecitationEngine.tajweedNoteForWord('أَن\u0652تُمْ'),
          contains('إخفاء'));
      expect(RecitationEngine.tajweedNoteForWord('أَنۢبِئْهُم'),
          contains('إقلاب'));
      expect(
          RecitationEngine.tajweedNoteForWord('مِنْ', nextWord: 'قَبْلُ'),
          contains('إخفاء'));
      expect(
          RecitationEngine.tajweedNoteForWord('مَنْ', nextWord: 'يَقُولُ'),
          contains('إدغام'));
    });
  });

  group('RecitationEngine.followPartial (live follow)', () {
    final tokens = RecitationEngine.buildTokens([
      const Ayah(
        number: 1,
        numberInSurah: 1,
        surahNumber: 1,
        text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
        normalizedText: 'بسم الله الرحمن الرحيم',
        juz: 1,
        page: 1,
      ),
    ]);

    test('counts matched words from the start index', () {
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله'],
      );
      expect(follow.matchedCount, 2);
      expect(follow.complete, isTrue);
    });

    test('a trailing partial prefix counts as matched but incomplete', () {
      // «ال» حرفان فقط: لا يطابقها wordsMatch (الاحتواء يشترط 3 أحرف)،
      // فيدخل فرع البادئة في followPartial فيُحسب مسموعاً جزئياً.
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'ال'],
      );
      expect(follow.matchedCount, 2);
      expect(follow.complete, isFalse);
    });

    test('stops counting at the first mismatch', () {
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'العالمين'],
      );
      expect(follow.matchedCount, 1);
      expect(follow.complete, isTrue);
    });

    test('resumes from a committed index without double counting', () {
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 2,
        spokenWords: ['الرحمن', 'الرحيم'],
      );
      expect(follow.matchedCount, 2);
      expect(follow.complete, isTrue);
    });

    test('empty partial matches nothing', () {
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: const [],
      );
      expect(follow.matchedCount, 0);
      expect(follow.complete, isTrue);
    });
  });
}
