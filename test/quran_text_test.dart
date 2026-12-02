import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';

void main() {
  group('normalizeArabic (Uthmani waw carrying a dagger alif)', () {
    test('spoken الصلاة matches Uthmani الصَّلَوٰةَ', () {
      expect(normalizeArabic('ٱلصَّلَوٰةَ'), 'الصلاه');
      expect(normalizeArabic('الصلاة'), 'الصلاه');
    });

    test('spoken الزكاة والحياة match their Uthmani spellings', () {
      expect(normalizeArabic('ٱلزَّكَوٰةَ'), 'الزكاه');
      expect(normalizeArabic('ٱلْحَيَوٰةِ'), 'الحياه');
    });

    test('الربا collapses وٰا to one Alif', () {
      expect(normalizeArabic('ٱلرِّبَوٰا۟'), 'الربا');
    });

    test('plural وٰا words like قالوا are unaffected', () {
      expect(normalizeArabic('قَالُوٓا۟'), 'قالوا');
    });

    test('dagger alif still maps to alif', () {
      expect(normalizeArabic('ٱلْعَٰلَمِينَ'), 'العالمين');
    });

    test('الربا with maddah between dagger alif and alif', () {
      expect(normalizeArabic('ٱلرِّبَوٰٓا۟'), 'الربا');
    });

    test('السماوات keeps its Waw (fatha between Waw and dagger alif)', () {
      expect(normalizeArabic('ٱلسَّمَٰوَٰتِ'), 'السماوات');
    });
  });

  group('normalizeArabic (Uthmani maqsura carrying a dagger alif)', () {
    test('word-final ىٰ is just the maqsura, not an extra alif', () {
      expect(normalizeArabic('عَلَىٰ'), 'علي');
      expect(normalizeArabic('عَلَىٰ'), normalizeArabic('على'));
      expect(normalizeArabic('إِلَىٰ'), 'الي');
      expect(normalizeArabic('حَتَّىٰ'), 'حتي');
      expect(normalizeArabic('مُوسَىٰ'), 'موسي');
      expect(normalizeArabic('ٱلْمَوْتَىٰ'), 'الموتي');
      expect(normalizeArabic('عَلَىٰٓ'), 'علي');
    });

    test('mid-word ىٰ becomes a full Alif before a suffix', () {
      expect(normalizeArabic('أَدْرَىٰكَ'), 'ادراك');
      expect(normalizeArabic('ٱلتَّوْرَىٰةِ'), 'التوراه');
      expect(normalizeArabic('هَدَىٰنَا'), 'هدانا');
      expect(normalizeArabic('أَتَىٰكَ'), 'اتاك');
    });
  });

  group('normalizeArabic (Uthmani إله)', () {
    test('spoken إله matches Uthmani إِلَٰهَ', () {
      expect(normalizeArabic('إِلَٰهَ'), 'اله');
      expect(normalizeArabic('إِلَٰهَ'), normalizeArabic('إله'));
      expect(normalizeArabic('وَإِلَٰهُكُمْ'), 'والهكم');
      expect(normalizeArabic('إِلَٰهَيْنِ'), 'الهين');
    });

    test('الأهل keeps its Alif (not confused with إله)', () {
      expect(normalizeArabic('ٱلْأَهْلِ'), 'الاهل');
      expect(normalizeArabic('أَهْلَ'), 'اهل');
    });
  });
}
