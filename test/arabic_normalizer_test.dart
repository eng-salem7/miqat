import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/arabic_normalizer.dart';

void main() {
  group('ArabicNormalizer (Uthmani superscript letters)', () {
    test('dagger alif maps to alif instead of disappearing', () {
      // \u0671 (alef wasla) \u0644 \u0652 \u0639 \u0670 (dagger alif)
      // \u0644 \u0645 \u064a \u0646 \u064e  ==  Uthmani "al-3aalamien"
      const uthmani = '\u0671\u0644\u0652\u0639\u0670\u0644\u0645\u064a\u0646\u064e';
      expect(ArabicNormalizer.normalize(uthmani), 'العالمين');
      expect(ArabicNormalizer.matches('العالمين', uthmani), isTrue);
    });

    test('superscript waw and yeh map to waw and yeh', () {
      expect(ArabicNormalizer.normalize('\u06e6'), 'و');
      expect(ArabicNormalizer.normalize('\u06e5'), 'ي');
    });

    test('plain words are unaffected', () {
      expect(ArabicNormalizer.normalize('بِسْمِ اللَّهِ'), 'بسم الله');
    });
  });

  group('ArabicNormalizer (Uthmani waw carrying a dagger alif)', () {
    // وٰ: the Waw is silent, the dagger Alif is the pronounced vowel.
    // Spoken "الصلاة" must match Uthmani "الصَّلَوٰةَ", etc.
    test('spoken الصلاة matches Uthmani الصَّلَوٰةَ', () {
      expect(ArabicNormalizer.normalize('ٱلصَّلَوٰةَ'), 'الصلاه');
      expect(ArabicNormalizer.matches('الصلاة', 'ٱلصَّلَوٰةَ'), isTrue);
      expect(ArabicNormalizer.matches('الصلاة', 'ٱلصَّلَوٰةِ'), isTrue);
      expect(ArabicNormalizer.matches('الصلاة', 'وَٱلصَّلَوٰةِ'), isTrue);
    });

    test('spoken الزكاة matches Uthmani الزَّكَوٰةَ', () {
      expect(ArabicNormalizer.normalize('ٱلزَّكَوٰةَ'), 'الزكاه');
      expect(ArabicNormalizer.matches('الزكاة', 'ٱلزَّكَوٰةِ'), isTrue);
    });

    test('spoken الحياة matches Uthmani الْحَيَوٰةَ', () {
      expect(ArabicNormalizer.normalize('ٱلْحَيَوٰةِ'), 'الحياه');
      expect(ArabicNormalizer.matches('الحياة', 'ٱلْحَيَوٰةَ'), isTrue);
    });

    test('مشكاة ومناة والربا match their Uthmani spellings', () {
      expect(ArabicNormalizer.normalize('مِشْكَوٰةٍ'), 'مشكاه');
      expect(ArabicNormalizer.matches('مشكاة', 'مِشْكَوٰةٍ'), isTrue);
      expect(ArabicNormalizer.normalize('مَنَوٰةَ'), 'مناه');
      expect(ArabicNormalizer.matches('مناة', 'مَنَوٰةَ'), isTrue);
      // وٰا collapses to one Alif, not a doubled one.
      expect(ArabicNormalizer.normalize('ٱلرِّبَوٰا۟'), 'الربا');
      expect(ArabicNormalizer.matches('الربا', 'ٱلرِّبَوٰا۟'), isTrue);
    });

    test('plural وٰا words like قالوا are unaffected', () {
      // قَالُوٓا۟ uses U+0653 (maddah), not the dagger Alif U+0670.
      expect(ArabicNormalizer.normalize('قَالُوٓا۟'), 'قالوا');
      expect(ArabicNormalizer.normalize('ءَامَنُوٓا۟'), 'ءامنوا');
    });

    test('السماوات keeps its Waw', () {
      expect(ArabicNormalizer.normalize('ٱلسَّمَٰوَٰتِ'), 'السماوات');
      expect(ArabicNormalizer.matches('السماوات', 'ٱلسَّمَٰوَٰتِ'), isTrue);
    });
  });

  group('ArabicNormalizer (Uthmani maqsura carrying a dagger alif)', () {
    test('word-final ىٰ is just the maqsura', () {
      expect(ArabicNormalizer.normalize('عَلَىٰ'), 'علي');
      expect(ArabicNormalizer.matches('على', 'عَلَىٰ'), isTrue);
      expect(ArabicNormalizer.matches('موسى', 'مُوسَىٰ'), isTrue);
      expect(ArabicNormalizer.matches('حتى', 'حَتَّىٰ'), isTrue);
      expect(ArabicNormalizer.matches('إلى', 'إِلَىٰ'), isTrue);
    });

    test('mid-word ىٰ becomes a full Alif before a suffix', () {
      expect(ArabicNormalizer.normalize('أَدْرَىٰكَ'), 'ادراك');
      expect(ArabicNormalizer.matches('أدراك', 'أَدْرَىٰكَ'), isTrue);
      expect(ArabicNormalizer.matches('هدانا', 'هَدَىٰنَا'), isTrue);
      expect(ArabicNormalizer.matches('التوراة', 'ٱلتَّوْرَىٰةِ'), isTrue);
    });
  });

  group('ArabicNormalizer (Uthmani إله)', () {
    test('spoken إله matches Uthmani إِلَٰهَ', () {
      expect(ArabicNormalizer.normalize('إِلَٰهَ'), 'اله');
      expect(ArabicNormalizer.matches('إله', 'إِلَٰهَ'), isTrue);
      expect(ArabicNormalizer.matches('إلهكم', 'وَإِلَٰهُكُمْ'), isTrue);
    });

    test('الأهل is not confused with إله', () {
      expect(ArabicNormalizer.normalize('ٱلْأَهْلِ'), 'الاهل');
      expect(ArabicNormalizer.matches('الأهل', 'ٱلْأَهْلِ'), isTrue);
      expect(ArabicNormalizer.matches('إله', 'ٱلْأَهْلِ'), isFalse);
    });
  });
}
