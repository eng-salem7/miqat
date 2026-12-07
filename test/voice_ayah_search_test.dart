import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/voice_ayah_search_service.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

void main() {
  group('VoiceAyahSearchService', () {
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
              text: '\u0671\u0644\u0652\u062d\u064e\u0645\u0652\u062f\u064f \u0644\u0650\u0644\u064e\u0651\u0647\u0650 \u0631\u064e\u0628\u0650\u0651 \u0671\u0644\u0652\u0639\u0670\u0644\u0645\u064a\u0646\u064e',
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

    test('exact phrase ranks first with full coverage', () {
      final hits = VoiceAyahSearchService.search(data, 'الحمد لله رب العالمين');
      expect(hits, isNotEmpty);
      expect(hits.first.ayah.numberInSurah, 2);
      expect(hits.first.score, 100);
      expect(hits.first.coverage, 1);
      expect(hits.first.mushafPosition, contains('صفحة ١'));
    });

    test('partial words still find the ayah', () {
      final hits = VoiceAyahSearchService.search(data, 'الحمد العالمين');
      expect(hits, isNotEmpty);
      expect(hits.first.ayah.numberInSurah, 2);
      expect(hits.first.coverage, 1);
    });

    test('single spoken word matches its ayah with position', () {
      final hits = VoiceAyahSearchService.search(data, 'أحد');
      expect(hits, isNotEmpty);
      expect(hits.first.surah.number, 112);
      expect(hits.first.juz, 30);
      expect(hits.first.page, 604);
      expect(hits.first.mushafPosition, contains('الجزء ٣٠'));
    });

    test('unrelated query returns nothing', () {
      final hits = VoiceAyahSearchService.search(data, 'xyzغيرموجود');
      expect(hits, isEmpty);
    });

    test('too-short query returns nothing', () {
      expect(VoiceAyahSearchService.search(data, 'ا'), isEmpty);
      expect(VoiceAyahSearchService.search(data, ''), isEmpty);
    });
  });
}
