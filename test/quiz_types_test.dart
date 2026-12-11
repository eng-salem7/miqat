import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/hifz/data/quiz_generator_service.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'package:miqat/features/quran/data/quran_repository.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';

/// اختبارات أنواع الأسئلة الجديدة في «اختبر نفسك» (ديسمبر 2026):
/// 6 أنواع مضافة + تأكيد سريان إصلاح البسملة في الأسئلة.
/// (حُذف نوع «كم عدد آيات السورة؟» في ديسمبر 2026 بطلب سالم.)
///
/// التوليد عشوائي، لذلك تُختبر الثوابت البنيوية لكل نوع لا أسئلة
/// بعينها، وبعدد كبير (300 سؤال) حتى تظهر كل الأنواع حتماً.
void main() {
  late final data = parseQuranJson(
    File('assets/data/quran.json').readAsStringSync(),
  );

  List<QuizQuestion> generateAll({int count = 300}) {
    return QuizGeneratorService.generateQuiz(
      quranData: data,
      targetSurahNumbers: List.generate(114, (i) => i + 1),
      count: count,
    );
  }

  group('البسملة في الأسئلة', () {
    /// بيانات مصغّرة حتمية للاختبارات المستهدفة: سورة البقرة بآياتها
    /// الأولى الحقيقية (آية 1 «الٓمٓ» فقط بلا بسملة)، وسور أخرى
    /// كافية للمشتتات، حتى لا تعتمد النتيجة على عشوائية التوليد.
    QuranData syntheticData() {
      Ayah ayah({
        required int number,
        required int numberInSurah,
        required int surahNumber,
        required String text,
        int page = 2,
      }) {
        return Ayah(
          number: number,
          numberInSurah: numberInSurah,
          surahNumber: surahNumber,
          text: text,
          normalizedText: normalizeArabic(text),
          juz: 1,
          page: page,
        );
      }

      Surah surah({
        required int number,
        required String name,
        required List<Ayah> ayahs,
      }) {
        return Surah(
          number: number,
          name: name,
          englishName: 'S$number',
          englishNameTranslation: 'Surah $number',
          revelationType: 'Meccan',
          ayahs: ayahs,
        );
      }

      final baqarah = surah(number: 2, name: 'البقرة', ayahs: [
        ayah(number: 8, numberInSurah: 1, surahNumber: 2, text: 'الٓمٓ'),
        ayah(
          number: 9,
          numberInSurah: 2,
          surahNumber: 2,
          text: 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ',
        ),
        ayah(
          number: 10,
          numberInSurah: 3,
          surahNumber: 2,
          text: 'ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ',
        ),
        ayah(number: 11, numberInSurah: 4, surahNumber: 2, text: 'وَٱلَّذِينَ يُؤْمِنُونَ بِمَآ أُنزِلَ إِلَيْكَ'),
        ayah(number: 12, numberInSurah: 5, surahNumber: 2, text: 'أُو۟لَٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ'),
        ayah(
          number: 13,
          numberInSurah: 6,
          surahNumber: 2,
          text: 'إِنَّ ٱلَّذِينَ كَفَرُوا۟ سَوَآءٌ عَلَيْهِمْ ءَأَنذَرْتَهُمْ أَمْ لَمْ تُنذِرْهُمْ لَا يُؤْمِنُونَ',
        ),
        ayah(
          number: 14,
          numberInSurah: 7,
          surahNumber: 2,
          text: 'خَتَمَ ٱللَّهُ عَلَىٰ قُلُوبِهِمْ وَعَلَىٰ سَمْعِهِمْ ۖ وَعَلَىٰٓ أَبْصَٰرِهِمْ غِشَٰوَةٌ ۖ وَلَهُمْ عَذَابٌ عَظِيمٌ',
        ),
      ]);
      final fatiha = surah(number: 1, name: 'الفاتحة', ayahs: [
        for (var i = 1; i <= 7; i++)
          ayah(
            number: i,
            numberInSurah: i,
            surahNumber: 1,
            text: i == 1 ? 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ' : 'نص آية الفاتحة $i',
            page: 1,
          ),
      ]);
      final ikhlas = surah(number: 112, name: 'الإخلاص', ayahs: [
        for (var i = 1; i <= 4; i++)
          ayah(
            number: 6000 + i,
            numberInSurah: i,
            surahNumber: 112,
            text: 'نص آية الإخلاص $i',
            page: 604,
          ),
      ]);
      final imran = surah(number: 3, name: 'آل عمران', ayahs: [
        for (var i = 1; i <= 5; i++)
          ayah(
            number: 300 + i,
            numberInSurah: i,
            surahNumber: 3,
            text: 'نص آية آل عمران $i',
            page: 50,
          ),
      ]);
      final surahs = [fatiha, baqarah, imran, ikhlas];
      final pages = <int, List<Ayah>>{};
      final juzs = <int, List<Ayah>>{};
      for (final s in surahs) {
        for (final a in s.ayahs) {
          pages.putIfAbsent(a.page, () => <Ayah>[]).add(a);
          juzs.putIfAbsent(a.juz, () => <Ayah>[]).add(a);
        }
      }
      return QuranData(surahs: surahs, pages: pages, juzs: juzs);
    }

    /// يولّد دفعات متكررة حتى تظهر حالة معينة (أو يفشل بعد 200
    /// استدعاء) — لأن كل استدعاء يحجز آياته فلا تتكرر، فالحالة
    /// النادرة تحتاج محاولات كثيرة لا دفعة واحدة كبيرة.
    List<QuizQuestion> generateUntil(
      QuranData d,
      bool Function(List<QuizQuestion>) found, {
      int count = 5,
    }) {
      var batch = <QuizQuestion>[];
      for (var i = 0; i < 200; i++) {
        batch = QuizGeneratorService.generateQuiz(
          quranData: d,
          targetSurahNumbers: [2],
          count: count,
        );
        if (found(batch)) return batch;
      }
      return batch;
    }

    test('آية البقرة 1 في الأسئلة «الٓمٓ» فقط بلا بسملة', () {
      expect(data.surah(2).ayahs.first.text, 'الٓمٓ');
      final questions = QuizGeneratorService.generateQuiz(
        quranData: data,
        targetSurahNumbers: [2],
        count: 60,
      );
      expect(questions, isNotEmpty);
      // لا سؤال في البقرة يحمل البسملة ملصوقة بأي نص آية.
      for (final q in questions) {
        final texts = [
          q.prompt,
          ...q.options.map((o) => o.text),
          q.explanation ?? '',
        ];
        for (final t in texts) {
          expect(
            normalizeArabic(t).contains('بسم الله الرحمان الرحيم'),
            isFalse,
            reason: 'سؤال ${q.type} يحمل البسملة: $t',
          );
        }
      }
    });

    test('سؤال «ما رقم هذه الآية؟» محذوف نهائياً ولا يظهر أبداً', () {
      // بطلب سالم (ديسمبر 2026): هذا النوع حُذف بالكامل من المولّد.
      // نولّد دفعات كثيرة على بيانات مصغّرة وكاملة، ونثبت أن لا
      // سؤال واحد يسأل عن رقم الآية، لا في العنوان ولا في الشرح.
      expect(QuizType.values.length, 9);
      final d = syntheticData();
      for (var i = 0; i < 50; i++) {
        final batch = QuizGeneratorService.generateQuiz(
          quranData: d,
          targetSurahNumbers: [1, 2, 3, 112],
          count: 10,
        );
        for (final q in batch) {
          expect(q.prompt.contains('ما رقم هذه الآية'), isFalse,
              reason: 'ظهر سؤال رقم آية محذوف: ${q.prompt}');
          expect(q.explanation?.contains('رقم هذه الآية'), isFalse);
        }
      }
      for (var i = 0; i < 5; i++) {
        final batch = generateAll(count: 300);
        expect(batch, isNotEmpty);
        for (final q in batch) {
          expect(q.prompt.contains('ما رقم هذه الآية'), isFalse,
              reason: 'ظهر سؤال رقم آية محذوف: ${q.prompt}');
        }
      }
    });

    test('مقطع تسميع يبدأ بالبقرة آية 1 أول كلمة متوقعة فيه «الٓمٓ»', () {
      final d = syntheticData();
      final questions = generateUntil(
        d,
        (qs) => qs.any(
          (q) =>
              q.type == QuizType.recitePassage &&
              q.passageAyahs!.first.numberInSurah == 1,
        ),
      );
      final passages = questions.where(
        (q) =>
            q.type == QuizType.recitePassage &&
            q.passageAyahs!.first.numberInSurah == 1,
      );
      expect(passages, isNotEmpty);
      for (final q in passages) {
        final tokens = RecitationEngine.buildTokens(q.passageAyahs!);
        expect(tokens.first.rawWord, 'الٓمٓ');
      }
    });
  });

  group('كل الأنواع تظهر في التوليد', () {
    test('الأنواع الـ 9 كلها تظهر في 300 سؤال', () {
      final questions = generateAll();
      expect(questions.length, greaterThan(100));
      final seen = questions.map((q) => q.type).toSet();
      for (final type in QuizType.values) {
        expect(seen, contains(type), reason: 'النوع $type لم يظهر');
      }
    });

    test('الأنواع القديمة الأربعة ما زالت سليمة البنية', () {
      final questions = generateAll();
      for (final q in questions.where(
        (q) =>
            q.type == QuizType.nextAyah ||
            q.type == QuizType.prevAyah ||
            q.type == QuizType.identifySurah ||
            q.type == QuizType.missingWord,
      )) {
        expect(q.options.length, 4);
        expect(q.options.where((o) => o.isCorrect).length, 1);
        expect(
          q.options.map((o) => o.text).toSet().length,
          4,
          reason: 'خيارات مكررة في ${q.type}',
        );
      }
    });
  });

  group('الأنواع الجديدة — البنية', () {
    test('اقرأ من … إلى …: 6–10 آيات متتالية من سورة واحدة', () {
      final questions = generateAll();
      final passages =
          questions.where((q) => q.type == QuizType.recitePassage);
      expect(passages, isNotEmpty);
      for (final q in passages) {
        final p = q.passageAyahs!;
        expect(p.length, inInclusiveRange(6, 10));
        expect(p.map((a) => a.surahNumber).toSet().length, 1);
        for (var i = 1; i < p.length; i++) {
          expect(p[i].numberInSurah, p[i - 1].numberInSurah + 1);
        }
        expect(q.prompt, contains(p.first.text));
        expect(q.prompt, contains(p.last.text));
        expect(q.options, isEmpty);
        final wordCount = p.fold<int>(
          0,
          (sum, a) => sum + a.text.trim().split(RegExp(r'\s+')).length,
        );
        expect(wordCount, lessThanOrEqualTo(150));
      }
    });

    test('أكمل الآية: الخيار الصحيح يكمل بداية السؤال', () {
      final questions = generateAll();
      final complete =
          questions.where((q) => q.type == QuizType.completeAyah);
      expect(complete, isNotEmpty);
      for (final q in complete) {
        expect(q.options.length, 4);
        expect(q.options.where((o) => o.isCorrect).length, 1);
        expect(
          q.options.map((o) => o.text).toSet().length,
          4,
        );
        // بداية السؤال + التكملة الصحيحة = نص الآية الكاملة.
        final head = q.prompt
            .split('\n')
            .last
            .replaceAll('«', '')
            .replaceAll(' …»', '')
            .trim();
        final tail = q.options.singleWhere((o) => o.isCorrect).text;
        final full = '$head $tail';
        // التحقق المباشر: الآية الكاملة موجودة في المصحف بنصها.
        final found = data.surahs.any(
          (s) => s.ayahs.any((a) => a.text.trim() == full),
        );
        expect(found, isTrue, reason: 'التكملة لا تعيد نص آية حقيقية: $full');
      }
    });

    test('رتّب الآيات: 4 آيات متتالية من سورة واحدة', () {
      final questions = generateAll();
      final ordered =
          questions.where((q) => q.type == QuizType.orderAyahs);
      expect(ordered, isNotEmpty);
      for (final q in ordered) {
        final items = q.orderAyahs!;
        expect(items.length, 4);
        expect(items.map((a) => a.surahNumber).toSet().length, 1);
        final sorted = List.of(items)
          ..sort((a, b) => a.numberInSurah.compareTo(b.numberInSurah));
        expect(sorted[1].numberInSurah, sorted[0].numberInSurah + 1);
        expect(sorted[3].numberInSurah, sorted[0].numberInSurah + 3);
        expect(q.options, isEmpty);
      }
    });

    test('لا سؤال «ما رقم هذه الآية؟» في أي توليد', () {
      // إثبات ثانٍ مستقل: نوع ayahNumber حُذف من QuizType أصلاً،
      // فلا يمكن توليده؛ والتأكيد هنا نصي على كل الأسئلة المولدة.
      final questions = generateAll(count: 500);
      expect(questions, isNotEmpty);
      expect(
        questions.where((q) => q.prompt.contains('ما رقم هذه الآية')),
        isEmpty,
      );
      expect(
        questions.where((q) => q.prompt.contains('ما رقم الآية')),
        isEmpty,
      );
    });

    test('في أي سورة وردت هذه الكلمة؟: الكلمة في السورة الصحيحة فقط', () {
      final questions = generateAll();
      final wordQs =
          questions.where((q) => q.type == QuizType.wordSurah);
      expect(wordQs, isNotEmpty);
      final wordPattern = RegExp(r'كلمة «([^»]+)»');
      for (final q in wordQs) {
        expect(q.options.length, 4);
        final word = wordPattern.firstMatch(q.prompt)!.group(1)!;
        final correctSurahName =
            q.options.singleWhere((o) => o.isCorrect).text;
        final correctSurah =
            data.surahs.singleWhere((s) => s.name == correctSurahName);
        final normWord = normalizeArabic(word);
        expect(
          correctSurah.ayahs.any(
            (a) => a.normalizedText.split(' ').contains(normWord),
          ),
          isTrue,
          reason: 'الكلمة «$word» ليست في $correctSurahName',
        );
        // المشتتات سور لا تحوي الكلمة.
        for (final opt in q.options.where((o) => !o.isCorrect)) {
          final other = data.surahs.singleWhere((s) => s.name == opt.text);
          expect(
            other.ayahs.any(
              (a) => a.normalizedText.split(' ').contains(normWord),
            ),
            isFalse,
            reason: 'المشتت ${opt.text} يحوي الكلمة أيضاً',
          );
        }
      }
    });

    test('ما السورة التي تبدأ بـ…؟: السؤال يحمل أول آية من السورة الصحيحة', () {
      final questions = generateAll();
      final openingQs =
          questions.where((q) => q.type == QuizType.surahOpening);
      expect(openingQs, isNotEmpty);
      for (final q in openingQs) {
        expect(q.options.length, 4);
        final correctSurahName =
            q.options.singleWhere((o) => o.isCorrect).text;
        final correctSurah =
            data.surahs.singleWhere((s) => s.name == correctSurahName);
        expect(q.prompt, contains(correctSurah.ayahs.first.text));
      }
    });
  });

  group('محرك التسميع للمقطع', () {
    test('محاذاة قراءة صحيحة لمقطع من البقرة تعطي دقة 16/18', () {
      final passage = data.surah(2).ayahs.sublist(0, 3);
      final tokens = RecitationEngine.buildTokens(passage);
      // 18 كلمة متوقعة، منها علامتا الوقف «ۛ» في الآية 2 لا تُنطقان
      // أصلاً، فالصحيح المنطوق 16 كلمة — أي دقة 89% ≥ حد النجاح 80%.
      expect(tokens.length, 18);
      final spoken = RecitationEngine.normalizeSpoken(
        'الم ذلك الكتاب لا ريب فيه هدى للمتقين الذين يؤمنون بالغيب ويقيمون الصلاة ومما رزقناهم ينفقون',
      );
      final alignment = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: spoken,
      );
      expect(alignment.correctCount, 16);
      expect(alignment.correctCount / tokens.length, greaterThanOrEqualTo(0.8));
    });

    test('قراءة ناقصة (توقف بعد الآية الأولى) دقتها أقل من 80%', () {
      final passage = data.surah(2).ayahs.sublist(0, 3);
      final tokens = RecitationEngine.buildTokens(passage);
      final spoken = RecitationEngine.normalizeSpoken('الم ذلك الكتاب لا ريب فيه');
      final alignment = RecitationEngine.align(
        tokens: tokens,
        startIndex: 0,
        spokenWords: spoken,
      );
      expect(alignment.correctCount / tokens.length, lessThan(0.8));
    });
  });

  group('توليد من نطاق سورة قصيرة', () {
    test('سورة الإخلاص (4 آيات) تولّد أسئلة دون انهيار', () {
      final questions = QuizGeneratorService.generateQuiz(
        quranData: data,
        targetSurahNumbers: [112],
        count: 10,
      );
      expect(questions, isNotEmpty);
      for (final q in questions) {
        expect(q.surahName, data.surah(112).name);
        if (q.type == QuizType.orderAyahs) {
          expect(q.orderAyahs!.length, 4);
        }
        if (q.type == QuizType.recitePassage) {
          expect(q.passageAyahs!.length, inInclusiveRange(6, 10));
        }
      }
    });
  });
}
