import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/presentation/widgets/surah_end_ornament.dart';

Surah _fakeSurah({
  required int number,
  required String name,
  required String revelationType,
  required int ayahCount,
}) {
  return Surah(
    number: number,
    name: name,
    englishName: '',
    englishNameTranslation: '',
    revelationType: revelationType,
    ayahs: List.generate(
      ayahCount,
      (i) => Ayah(
        number: i + 1,
        numberInSurah: i + 1,
        surahNumber: number,
        text: 'آية ${i + 1}',
        normalizedText: 'آية ${i + 1}',
        juz: 1,
        page: 1,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('isLastAyahOfSurah', () {
    test('آخر آية في الصافات (182 من 182) صحيحة، وما قبلها ليست', () {
      final saffat = _fakeSurah(
        number: 37,
        name: 'سُورَةُ الصَّافَّاتِ',
        revelationType: 'Meccan',
        ayahCount: 182,
      );
      expect(isLastAyahOfSurah(saffat, saffat.ayahs[181]), isTrue);
      expect(isLastAyahOfSurah(saffat, saffat.ayahs[180]), isFalse);
      expect(isLastAyahOfSurah(saffat, saffat.ayahs[0]), isFalse);
    });
  });

  group('SurahEndOrnament', () {
    testWidgets('نهاية الصافات: الاسم ومكية وآياتها ١٨٢', (tester) async {
      final saffat = _fakeSurah(
        number: 37,
        name: 'سُورَةُ الصَّافَّاتِ',
        revelationType: 'Meccan',
        ayahCount: 182,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SurahEndOrnament(surah: saffat)),
        ),
      );

      expect(find.text('سُورَةُ الصَّافَّاتِ'), findsOneWidget);
      expect(find.text('مكية'), findsOneWidget);
      expect(find.text('آياتها ١٨٢'), findsOneWidget);
    });

    testWidgets('نهاية محمد: مدنية وآياتها ٣٨', (tester) async {
      final muhammad = _fakeSurah(
        number: 47,
        name: 'سُورَةُ مُحَمَّدٍ',
        revelationType: 'Medinan',
        ayahCount: 38,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SurahEndOrnament(surah: muhammad)),
        ),
      );

      expect(find.text('سُورَةُ مُحَمَّدٍ'), findsOneWidget);
      expect(find.text('مدنية'), findsOneWidget);
      expect(find.text('آياتها ٣٨'), findsOneWidget);
    });

    testWidgets('اسم السورة بخط المصحف العثماني', (tester) async {
      final saffat = _fakeSurah(
        number: 37,
        name: 'سُورَةُ الصَّافَّاتِ',
        revelationType: 'Meccan',
        ayahCount: 182,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SurahEndOrnament(surah: saffat)),
        ),
      );

      final nameText = tester.widget<Text>(find.text('سُورَةُ الصَّافَّاتِ'));
      expect(nameText.style?.fontFamily, 'Uthmani');
    });
  });
}
