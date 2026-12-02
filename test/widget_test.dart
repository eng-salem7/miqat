import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/prayer_times/data/adhan_calculator.dart';
import 'package:miqat/features/quran/data/quran_repository.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/screens/quran_page_screen.dart';

const String _sampleQuranJson = '''
{
  "code": 200,
  "status": "OK",
  "data": {
    "surahs": [
      {
        "number": 1,
        "name": "سُورَةُ ٱلْفَاتِحَةِ",
        "englishName": "Al-Faatiha",
        "englishNameTranslation": "The Opening",
        "revelationType": "Meccan",
        "ayahs": [
          {"number": 1, "text": "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ", "numberInSurah": 1, "juz": 1, "manzil": 1, "page": 1, "ruku": 1, "hizbQuarter": 1, "sajda": false}
        ]
      }
    ]
  }
}
''';

void main() {
  test('Sana\'a prayers are returned in chronological order', () {
    final prayers = const AdhanCalculator().prayersOn(DateTime(2026, 11, 25));

    expect(prayers.length, 6);
    for (var i = 1; i < prayers.length; i++) {
      expect(prayers[i].time.isAfter(prayers[i - 1].time), isTrue);
    }
  });

  test('normalizeArabic removes tashkeel and unifies alef forms', () {
    expect(normalizeArabic('إِلَٰهٌ'), 'اله');
  });

  test('parseQuranJson reads the risan schema and indexes pages and juz', () {
    final data = parseQuranJson(_sampleQuranJson);

    expect(data.surahs.single.englishName, 'Al-Faatiha');
    expect(data.surahs.single.revelationType, 'Meccan');
    expect(data.pages[1]!.single.numberInSurah, 1);
    expect(data.juzs[1]!.single.number, 1);
  });

  test('formatSurahAudioUrl formats surah number with 3 digits and Mp3Quran URL', () {
    expect(QuranPageScreen.formatSurahAudioUrl(1), 'https://server8.mp3quran.net/afs/001.mp3');
    expect(QuranPageScreen.formatSurahAudioUrl(18), 'https://server8.mp3quran.net/afs/018.mp3');
    expect(QuranPageScreen.formatSurahAudioUrl(114), 'https://server8.mp3quran.net/afs/114.mp3');
  });

  test('formatAyahAudioUrl formats global ayah number with AlQuran.cloud URL', () {
    expect(QuranPageScreen.formatAyahAudioUrl(1),
        'https://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3');
    expect(QuranPageScreen.formatAyahAudioUrl(262),
        'https://cdn.islamic.network/quran/audio/128/ar.alafasy/262.mp3');
  });
}
