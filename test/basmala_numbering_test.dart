import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/voice_ayah_search_service.dart';
import 'package:miqat/features/quran/data/mutashabihat_service.dart';
import 'package:miqat/features/quran/data/quran_repository.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';

/// البسملة بصيغة مبسطة (بلا تشكيل كامل) — تكفي لاختبار منطق الفصل،
/// لأن المقارنة تتم بعد التطبيع. الصيغ العثمانية الحقيقية تُختبر
/// على ملف البيانات الفعلي في مجموعة «real asset» أدناه.
const String _simpleBasmala = 'بسم الله الرحمن الرحيم';

Map<String, dynamic> _ayahJson({
  required int number,
  required int numberInSurah,
  required String text,
  int juz = 1,
  int page = 1,
}) {
  return {
    'number': number,
    'text': text,
    'numberInSurah': numberInSurah,
    'juz': juz,
    'page': page,
  };
}

Map<String, dynamic> _surahJson({
  required int number,
  required String name,
  required List<Map<String, dynamic>> ayahs,
}) {
  return {
    'number': number,
    'name': name,
    'englishName': 'S$number',
    'englishNameTranslation': 'Surah $number',
    'revelationType': 'Meccan',
    'ayahs': ayahs,
  };
}

/// بيانات مصغّرة بصيغة AlQuranCloud تحاكي الحالات الأربع:
/// الفاتحة (البسملة آية 1 مع BOM)، والبقرة (بسملة + الم، وآية
/// الكرسي 255، و286 آية)، والتوبة (بلا بسملة)، والتين (بسملة
/// بصيغة «بِّسْمِ»).
String _sampleQuranJson() {
  final fatihaAyahs = <Map<String, dynamic>>[
    _ayahJson(number: 1, numberInSurah: 1, text: '\uFEFF$_simpleBasmala', page: 1),
    for (var i = 2; i <= 7; i++)
      _ayahJson(number: i, numberInSurah: i, text: 'نص آية الفاتحة $i', page: 1),
  ];

  final baqarahAyahs = <Map<String, dynamic>>[
    _ayahJson(number: 8, numberInSurah: 1, text: '$_simpleBasmala الٓمٓ', page: 2),
    for (var i = 2; i <= 286; i++)
      _ayahJson(
        number: 7 + i,
        numberInSurah: i,
        text: i == 255 ? 'الله لا إله إلا هو الحي القيوم' : 'نص آية البقرة $i',
        juz: i <= 255 ? 3 : 3,
        page: 2,
      ),
  ];

  final tawbahAyahs = <Map<String, dynamic>>[
    _ayahJson(number: 1000, numberInSurah: 1, text: 'براءة من الله ورسوله', page: 100),
    for (var i = 2; i <= 129; i++)
      _ayahJson(number: 999 + i, numberInSurah: i, text: 'نص آية التوبة $i', page: 100),
  ];

  final tinAyahs = <Map<String, dynamic>>[
    // صيغة «بِّسْمِ» (شدة على الباء) كما في سورتي التين والقدر.
    _ayahJson(number: 2000, numberInSurah: 1, text: 'بِّسْمِ الله الرحمن الرحيم والتين', page: 200),
    for (var i = 2; i <= 8; i++)
      _ayahJson(number: 1999 + i, numberInSurah: i, text: 'نص آية التين $i', page: 200),
  ];

  return jsonEncode({
    'code': 200,
    'status': 'OK',
    'data': {
      'surahs': [
        _surahJson(number: 1, name: 'الفاتحة', ayahs: fatihaAyahs),
        _surahJson(number: 2, name: 'البقرة', ayahs: baqarahAyahs),
        _surahJson(number: 9, name: 'التوبة', ayahs: tawbahAyahs),
        _surahJson(number: 95, name: 'التين', ayahs: tinAyahs),
      ],
    },
  });
}

void main() {
  group('splitLeadingBasmala', () {
    test('يفصل البسملة عن بقية الآية ويعيدها بنصها الأصلي', () {
      final split = splitLeadingBasmala('$_simpleBasmala الٓمٓ');
      expect(split.basmala, _simpleBasmala);
      expect(split.text, 'الٓمٓ');
    });

    test('يقبل صيغة «بِّسْمِ» (شدة على الباء) في التين والقدر', () {
      final split =
          splitLeadingBasmala('بِّسْمِ الله الرحمن الرحيم والتين');
      expect(split.basmala, 'بِّسْمِ الله الرحمن الرحيم');
      expect(split.text, 'والتين');
    });

    test('يعيد null لنص بلا بسملة بادئة', () {
      final split = splitLeadingBasmala('براءة من الله ورسوله');
      expect(split.basmala, isNull);
      expect(split.text, 'براءة من الله ورسوله');
    });

    test('لا يفصل شيئاً عندما يكون النص كله هو البسملة (الفاتحة)', () {
      final split = splitLeadingBasmala('\uFEFF$_simpleBasmala');
      expect(split.basmala, isNull);
      expect(split.text, _simpleBasmala);
    });

    test('يزيل حرف BOM من أول النص', () {
      final split = splitLeadingBasmala('\uFEFFالحمد لله رب العالمين');
      expect(split.text, 'الحمد لله رب العالمين');
    });
  });

  group('stripLeadingBasmalaWords', () {
    test('يحذف كلمات البسملة الأربع البادئة من الكلام المنطوق', () {
      expect(
        stripLeadingBasmalaWords(['بسم', 'الله', 'الرحمن', 'الرحيم', 'الم']),
        ['الم'],
      );
    });

    test('يحذف بادئة جزئية (نطق البسملة ثم توقف)', () {
      expect(
        stripLeadingBasmalaWords(['بسم', 'الله']),
        isEmpty,
      );
    });

    test('لا يحذف شيئاً عندما لا يبدأ الكلام بالبسملة', () {
      expect(
        stripLeadingBasmalaWords(['الحمد', 'لله']),
        ['الحمد', 'لله'],
      );
    });
  });

  group('parseQuranJson — basmala numbering (synthetic data)', () {
    late final data = parseQuranJson(_sampleQuranJson());

    test('الفاتحة 7 آيات والبسملة فيها آية 1 (مع إزالة BOM)', () {
      final fatiha = data.surah(1);
      expect(fatiha.ayahs.length, 7);
      expect(fatiha.basmala, isNull);
      expect(fatiha.ayahs.first.numberInSurah, 1);
      expect(fatiha.ayahs.first.text, _simpleBasmala);
      expect(fatiha.ayahs.first.text.contains('\uFEFF'), isFalse);
    });

    test('البقرة 286 آية والبسملة ليست منها وآيتها 1 هي «الٓمٓ» فقط', () {
      final baqarah = data.surah(2);
      expect(baqarah.ayahs.length, 286);
      expect(baqarah.basmala, _simpleBasmala);
      expect(baqarah.ayahs.first.numberInSurah, 1);
      expect(baqarah.ayahs.first.text, 'الٓمٓ');
      expect(baqarah.ayahs.first.normalizedText, 'الم');
    });

    test('التوبة 129 آية بلا بسملة', () {
      final tawbah = data.surah(9);
      expect(tawbah.ayahs.length, 129);
      expect(tawbah.basmala, isNull);
      expect(tawbah.ayahs.first.text.startsWith('براءة'), isTrue);
    });

    test('البسملة بصيغة «بِّسْمِ» تُفصل أيضاً (التين)', () {
      final tin = data.surah(95);
      expect(tin.basmala, isNotNull);
      expect(tin.ayahs.first.text, 'والتين');
    });

    test('آية الكرسي رقمها 255 في البقرة', () {
      final baqarah = data.surah(2);
      final kursi = baqarah.ayahs[254];
      expect(kursi.numberInSurah, 255);
      expect(kursi.text, contains('الحي القيوم'));
    });

    test('فهارس الصفحات والأجزاء ما زالت تشمل الآية 1 بعد الفصل', () {
      expect(data.pages[2]!.first.numberInSurah, 1);
      expect(data.pages[2]!.first.surahNumber, 2);
      expect(data.pages[2]!.first.text, 'الٓمٓ');
    });

    test('تسميع البقرة: أول كلمة متوقعة «الٓمٓ» وليست من البسملة', () {
      final tokens = RecitationEngine.buildTokens(data.surah(2).ayahs);
      expect(tokens.first.rawWord, 'الٓمٓ');
      expect(tokens.first.ayahNumber, 1);
      expect(
        tokens.where((t) => t.ayahNumber == 1).map((t) => t.rawWord),
        ['الٓمٓ'],
      );
    });

    test('بحث البسملة يعيد الفاتحة فقط لا كل أوائل السور', () {
      final hits = QuranRepository().search(data, 'بسم الله الرحمن الرحيم');
      expect(hits.map((h) => h.surah.number), [1]);
      expect(hits.single.ayah.numberInSurah, 1);
    });

    test('بحث «الم» يجد البقرة آية 1', () {
      final hits = VoiceAyahSearchService.search(data, 'الم');
      expect(
        hits.any((h) => h.surah.number == 2 && h.ayah.numberInSurah == 1),
        isTrue,
      );
    });
  });

  group('parseQuranJson — basmala numbering (real asset)', () {
    test('ملف البيانات الفعلي: الترقيم الصحيح في كل السور', () async {
      final raw = await File('assets/data/quran.json').readAsString();
      final data = parseQuranJson(raw);

      expect(data.surahs.length, 114);
      expect(
        data.surahs.fold<int>(0, (sum, s) => sum + s.ayahs.length),
        6236,
      );

      // الفاتحة: 7 آيات، والبسملة آية 1 بلا BOM.
      final fatiha = data.surah(1);
      expect(fatiha.ayahs.length, 7);
      expect(fatiha.basmala, isNull);
      expect(fatiha.ayahs.first.text.contains('\uFEFF'), isFalse);
      // الألف الخنجرية في «ٱلرَّحْمَٰنِ» تُطبَّع ألفاً كاملة.
      expect(
        fatiha.ayahs.first.normalizedText,
        'بسم الله الرحمان الرحيم',
      );

      // البقرة: 286 آية، وآيتها 1 «الٓمٓ» فقط، والبسملة ترويسة.
      final baqarah = data.surah(2);
      expect(baqarah.ayahs.length, 286);
      expect(baqarah.ayahs.first.text, 'الٓمٓ');
      expect(baqarah.basmala, fatiha.ayahs.first.text);
      expect(baqarah.ayahs.first.normalizedText, 'الم');

      // آية الكرسي رقمها 255 لا 256، ورقمها العام في المصحف 262.
      final kursi = baqarah.ayahs[254];
      expect(kursi.numberInSurah, 255);
      expect(kursi.number, 262);
      expect(kursi.normalizedText, contains('الحي القيوم'));

      // التوبة: 129 آية بلا بسملة.
      final tawbah = data.surah(9);
      expect(tawbah.ayahs.length, 129);
      expect(tawbah.basmala, isNull);
      expect(tawbah.ayahs.first.normalizedText, startsWith('براءه'));

      // 112 سورة لها بسملة ترويسة (كل السور عدا الفاتحة — البسملة
      // فيها آية 1 — والتوبة — لا بسملة لها).
      final withBasmala =
          data.surahs.where((s) => s.basmala != null).toList();
      expect(withBasmala.length, 112);
      expect(withBasmala.map((s) => s.number), isNot(contains(1)));
      expect(withBasmala.map((s) => s.number), isNot(contains(9)));

      // المتشابهات: البقرة آية 1 لم تعد «شبيهة» بالفاتحة آية 1
      // عبر ثلاثية البسملة المشتركة.
      final similar =
          MutashabihatService.instanceFor(data).findSimilar(baqarah.ayahs.first);
      expect(similar.map((s) => s.ayah.number), isNot(contains(1)));
    });
  });
}
