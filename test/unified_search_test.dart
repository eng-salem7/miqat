import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/search/data/unified_search_service.dart';

void main() {
  group('UnifiedSearchService.searchLocal', () {
    final data = QuranData(
      surahs: [
        Surah(
          number: 1,
          name: 'الفاتحة',
          englishName: 'Al-Faatiha',
          englishNameTranslation: 'The Opening',
          revelationType: 'Meccan',
          ayahs: [
            const Ayah(
              number: 1,
              numberInSurah: 1,
              surahNumber: 1,
              text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
              normalizedText: 'بسم الله الرحمن الرحيم',
              juz: 1,
              page: 1,
            ),
            const Ayah(
              number: 2,
              numberInSurah: 2,
              surahNumber: 1,
              text: 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
              normalizedText: 'الحمد لله رب العالمين',
              juz: 1,
              page: 1,
            ),
          ],
        ),
        Surah(
          number: 112,
          name: 'الإخلاص',
          englishName: 'Al-Ikhlaas',
          englishNameTranslation: 'Sincerity',
          revelationType: 'Meccan',
          ayahs: [
            const Ayah(
              number: 6226,
              numberInSurah: 1,
              surahNumber: 112,
              text: 'قُلْ هُوَ اللَّهُ أَحَدٌ',
              normalizedText: 'قل هو الله احد',
              juz: 30,
              page: 604,
            ),
          ],
        ),
      ],
      pages: const {},
      juzs: const {},
    );

    test('ayah search finds the verse with surah and ayah number', () {
      final results = UnifiedSearchService.searchLocal(data, 'الحمد لله');
      expect(results.ayahs, isNotEmpty);
      expect(results.ayahs.first.surah.name, 'الفاتحة');
      expect(results.ayahs.first.ayah.numberInSurah, 2);
      expect(results.ayahs.first.ayah.page, 1);
    });

    test('dhikr search finds morning adhkar by their text', () {
      // «أصبحنا» من نص أول أذكار الصباح في البيانات المحلية.
      final results = UnifiedSearchService.searchLocal(data, 'أصبحنا');
      expect(results.adhkar, isNotEmpty);
      expect(results.adhkar.first.category.id, 'morning');
    });

    test('one word can return both ayahs and adhkar sections', () {
      final results = UnifiedSearchService.searchLocal(data, 'الحمد');
      expect(results.ayahs, isNotEmpty);
      // الأذكار تحوي «الحمد لله» أيضاً (مثلاً في أذكار الصباح).
      expect(results.totalCount, greaterThan(results.ayahs.length));
    });

    test('unknown word returns empty results', () {
      final results = UnifiedSearchService.searchLocal(data, 'xyzغيرموجود');
      expect(results.isEmpty, isTrue);
    });

    test('too-short query returns empty results', () {
      expect(UnifiedSearchService.searchLocal(data, '').isEmpty, isTrue);
      expect(UnifiedSearchService.searchLocal(data, 'ا').isEmpty, isTrue);
    });
  });
}
