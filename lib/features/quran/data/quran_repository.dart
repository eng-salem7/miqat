import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/quran_models.dart';
import '../domain/quran_text.dart';

/// Loads the bundled risan/quran-json file once and keeps it in memory.
///
/// Expected root shape: { "code": 200, "status": "OK", "data": { "surahs": [ ... ] } }
class QuranRepository {
  static const String assetPath = 'assets/data/quran.json';
  static const int pageCount = 604;
  static const int juzCount = 30;

  QuranData? _cache;

  Future<QuranData> load() async {
    final cached = _cache;
    if (cached != null) return cached;

    final raw = await rootBundle.loadString(assetPath);
    final data = await compute(parseQuranJson, raw);
    _cache = data;
    return data;
  }

  List<QuranSearchHit> search(QuranData data, String query, {int limit = 100}) {
    final q = normalizeArabic(query);
    if (q.isEmpty) return const [];

    final hits = <QuranSearchHit>[];
    for (final surah in data.surahs) {
      for (final ayah in surah.ayahs) {
        if (ayah.normalizedText.contains(q)) {
          hits.add(QuranSearchHit(surah: surah, ayah: ayah));
          if (hits.length >= limit) return hits;
        }
      }
    }
    return hits;
  }
}

/// Top-level so it can run in a background isolate via [compute].
QuranData parseQuranJson(String raw) {
  final root = jsonDecode(raw) as Map<String, dynamic>;
  final surahJson = (root['data'] as Map<String, dynamic>)['surahs'] as List<dynamic>;

  final surahs = <Surah>[];
  final pages = <int, List<Ayah>>{};
  final juzs = <int, List<Ayah>>{};

  for (final s in surahJson) {
    final surahMap = s as Map<String, dynamic>;
    final surahNumber = surahMap['number'] as int;
    final ayahs = <Ayah>[];

    for (final a in surahMap['ayahs'] as List<dynamic>) {
      final ayahMap = a as Map<String, dynamic>;
      final text = ayahMap['text'] as String;
      final ayah = Ayah(
        number: ayahMap['number'] as int,
        numberInSurah: ayahMap['numberInSurah'] as int,
        surahNumber: surahNumber,
        text: text,
        normalizedText: normalizeArabic(text),
        juz: ayahMap['juz'] as int,
        page: ayahMap['page'] as int,
      );
      ayahs.add(ayah);
      pages.putIfAbsent(ayah.page, () => <Ayah>[]).add(ayah);
      juzs.putIfAbsent(ayah.juz, () => <Ayah>[]).add(ayah);
    }

    surahs.add(Surah(
      number: surahNumber,
      name: surahMap['name'] as String,
      englishName: surahMap['englishName'] as String? ?? '',
      englishNameTranslation: surahMap['englishNameTranslation'] as String? ?? '',
      revelationType: surahMap['revelationType'] as String? ?? '',
      ayahs: ayahs,
    ));
  }

  return QuranData(surahs: surahs, pages: pages, juzs: juzs);
}
