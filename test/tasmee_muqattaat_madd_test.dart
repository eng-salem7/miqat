import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// إصلاح 2026-12-12 بطلب المستخدم: الحروف المقطعة تُقرأ
/// بأسمائها (ألف لام ميم، حا ميم) والتعرف لا يتبع المدود،
/// فكان ينطق الكلمة نفسها ولا تُحتسب.
void main() {
  group('الحروف المقطعة بأسمائها', () {
    test('ألف لام ميم تُدمج إلى الم', () {
      expect(
        RecitationEngine.normalizeSpoken('ألف لام ميم'),
        ['الم'],
      );
      expect(
        RecitationEngine.normalizeSpoken('الف لام ميم ذلك الكتاب'),
        ['الم', 'ذلك', 'الكتاب'],
      );
    });

    test('حا ميم وحاميم إلى حم', () {
      expect(RecitationEngine.normalizeSpoken('حا ميم'), ['حم']);
      expect(RecitationEngine.normalizeSpoken('حاميم'), ['حم']);
      expect(
        RecitationEngine.normalizeSpoken('حا ميم تنزيل الكتاب'),
        ['حم', 'تنزيل', 'الكتاب'],
      );
    });

    test('بقية الحروف المقطعة', () {
      expect(RecitationEngine.normalizeSpoken('يا سين'), ['يس']);
      expect(RecitationEngine.normalizeSpoken('ياسين'), ['يس']);
      expect(RecitationEngine.normalizeSpoken('طا ها'), ['طه']);
      expect(RecitationEngine.normalizeSpoken('طاها'), ['طه']);
      expect(RecitationEngine.normalizeSpoken('طا سين ميم'), ['طسم']);
      expect(
        RecitationEngine.normalizeSpoken('كاف ها يا عين صاد'),
        ['كهيعص'],
      );
      expect(RecitationEngine.normalizeSpoken('عين سين قاف'), ['عسق']);
      expect(RecitationEngine.normalizeSpoken('ألف لام را'), ['الر']);
    });

    test('كلمة مفردة مثل يا لا تُدمج', () {
      expect(
        RecitationEngine.normalizeSpoken('يا أيها الناس'),
        ['يا', 'ايها', 'الناس'],
      );
    });

    test('المفردة بأسمائها تطابق حرفها', () {
      expect(RecitationEngine.wordsMatch('قاف', 'ق'), isTrue);
      expect(RecitationEngine.wordsMatch('صاد', 'ص'), isTrue);
      expect(RecitationEngine.wordsMatch('نون', 'ن'), isTrue);
      expect(RecitationEngine.wordsMatch('حاميم', 'حم'), isTrue);
    });

    test('محاذاة كاملة: ألف لام ميم ذلك الكتاب', () {
      const ayah = Ayah(
        number: 8,
        numberInSurah: 1,
        surahNumber: 2,
        text: 'الٓمٓ',
        normalizedText: 'الم',
        juz: 1,
        page: 2,
      );
      const ayah2 = Ayah(
        number: 9,
        numberInSurah: 2,
        surahNumber: 2,
        text: 'ذَٰلِكَ الْكِتَابُ',
        normalizedText: 'ذلك الكتاب',
        juz: 1,
        page: 2,
      );
      final tokens = RecitationEngine.buildTokens([ayah, ayah2]);
      final spoken =
          RecitationEngine.normalizeSpoken('ألف لام ميم ذالك الكتاب');
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: spoken,
      );
      expect(result.correctCount, 3);
      expect(result.nextIndex, 3);
      expect(result.substitutedCount, 0);
    });

    test('متابعة جزئية: قال ألف ولم يكمل', () {
      const ayah = Ayah(
        number: 8,
        numberInSurah: 1,
        surahNumber: 2,
        text: 'الٓمٓ',
        normalizedText: 'الم',
        juz: 1,
        page: 2,
      );
      final tokens = RecitationEngine.buildTokens([ayah]);
      final follow = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: RecitationEngine.normalizeSpoken('ألف'),
      );
      expect(follow.matchedCount, 1);
      expect(follow.complete, isFalse);
      final follow2 = RecitationEngine.followPartial(
        tokens: tokens,
        startIndex: 0,
        spokenWords: RecitationEngine.normalizeSpoken('ألف لام'),
      );
      expect(follow2.matchedCount, 1);
      expect(follow2.complete, isFalse);
    });
  });

  group('المدود والحروف المتقاربة', () {
    test('مد مكتوب أو محذوف لا يمنع المطابقة', () {
      expect(RecitationEngine.wordsMatch('ذالك', 'ذلك'), isTrue);
      expect(RecitationEngine.wordsMatch('هاذا', 'هذا'), isTrue);
      expect(RecitationEngine.wordsMatch('الرحمان', 'الرحمن'), isTrue);
      expect(RecitationEngine.wordsMatch('يقولون', 'يقلون'), isTrue);
      expect(RecitationEngine.wordsMatch('مالك', 'ملك'), isTrue);
    });

    test('حروف متقاربة يخلطها التعرف', () {
      expect(RecitationEngine.wordsMatch('السراط', 'الصراط'), isTrue);
      expect(RecitationEngine.wordsMatch('اهدنا', 'اهدنا'), isTrue);
      expect(RecitationEngine.wordsMatch('المستكيم', 'المستقيم'), isTrue);
    });

    test('كلمة مختلفة فعلاً لا تطابق', () {
      expect(RecitationEngine.wordsMatch('الظالمين', 'العالمين'), isFalse);
      expect(RecitationEngine.wordsMatch('الجنة', 'العالمين'), isFalse);
      expect(RecitationEngine.wordsMatch('الله', 'الرحمن'), isFalse);
    });
  });

  group('لصق التعرف وفصله وتكراره', () {
    const ayah = Ayah(
      number: 1,
      numberInSurah: 1,
      surahNumber: 1,
      text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      normalizedText: 'بسم الله الرحمن الرحيم',
      juz: 1,
      page: 1,
    );

    test('كلمتان منطوقتان لكلمة واحدة', () {
      final tokens = RecitationEngine.buildTokens([ayah]);
      final result = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله', 'الرح', 'من', 'الرحيم'],
      );
      expect(result.correctCount, 4);
      expect(result.substitutedCount, 0);
    });

    test('تكرار آخر كلمة بعد الاستئناف لا يُحسب خطأ', () {
      final tokens = RecitationEngine.buildTokens([ayah]);
      final first = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله'],
      );
      final second = RecitationEngine.align(
        tokens: tokens,
        startIndex: first.nextIndex,
        spokenWords: ['الله', 'الرحمن', 'الرحيم'],
      );
      expect(second.correctCount, 2);
      expect(second.substitutedCount, 0);
      expect(second.nextIndex, 4);
    });
  });
}
