import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/quran/data/mutashabihat_service.dart';
import 'package:miqat/features/quran/data/quran_repository.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/presentation/widgets/mutashabihat_dot.dart';

Ayah _ayah({
  required int number,
  required int numberInSurah,
  required int surahNumber,
  required String normalizedText,
  int page = 1,
}) {
  return Ayah(
    number: number,
    numberInSurah: numberInSurah,
    surahNumber: surahNumber,
    text: normalizedText,
    normalizedText: normalizedText,
    juz: 1,
    page: page,
  );
}

/// بيانات مصغّرة:
/// - آيتان تشتركان في عبارة من ٦ كلمات (تشابه قوي) -> نقطة.
/// - آيتان تشتركان في عبارة من ٥ كلمات فقط (تشابه ضعيف) -> بلا نقطة.
/// - آيتان قصيرتان تشتركان في كلمة نادرة واحدة (مسار الاحتياط
///   في hasSimilar) -> بلا نقطة، لأنهما أقصر من حد القوة.
QuranData _sampleData() {
  final a1 = _ayah(
    number: 1,
    numberInSurah: 1,
    surahNumber: 1,
    normalizedText: 'ان الذين امنوا وعملوا الصالحات لهم اجر عظيم',
  );
  final a2 = _ayah(
    number: 2,
    numberInSurah: 2,
    surahNumber: 1,
    normalizedText: 'نص فريد لا يتكرر ابدا',
  );
  final a8 = _ayah(
    number: 8,
    numberInSurah: 1,
    surahNumber: 2,
    normalizedText: 'ان الذين امنوا وعملوا الصالحات لهم جنات تجري',
  );
  final a9 = _ayah(
    number: 9,
    numberInSurah: 2,
    surahNumber: 2,
    normalizedText: 'مدهامتان',
  );
  final a10 = _ayah(
    number: 10,
    numberInSurah: 3,
    surahNumber: 2,
    normalizedText: 'مدهامتان خضراء',
  );
  final a11 = _ayah(
    number: 11,
    numberInSurah: 4,
    surahNumber: 2,
    normalizedText: 'نص فريد لا يتكرر ابدا في مكان اخر',
  );
  final surah1 = Surah(
    number: 1,
    name: 'سورة 1',
    englishName: '',
    englishNameTranslation: '',
    revelationType: 'Meccan',
    ayahs: [a1, a2],
  );
  final surah2 = Surah(
    number: 2,
    name: 'سورة 2',
    englishName: '',
    englishNameTranslation: '',
    revelationType: 'Meccan',
    ayahs: [a8, a9, a10, a11],
  );
  final all = [a1, a2, a8, a9, a10, a11];
  return QuranData(
    surahs: [surah1, surah2],
    pages: {1: all},
    juzs: {1: all},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mutashabihatAyahNumbers — بيانات مصغّرة', () {
    test('تشابه قوي فقط يحمل النقطة، والضعيف خارجها', () {
      final data = _sampleData();
      final numbers = mutashabihatAyahNumbers(data, data.pages[1]!);

      // عبارة مشتركة من ٦ كلمات («ان الذين امنوا وعملوا
      // الصالحات لهم») — تشابه قوي.
      expect(numbers.contains(1), isTrue);
      expect(numbers.contains(8), isTrue);
      // عبارة مشتركة من ٥ كلمات فقط — تشابه ضعيف، بلا نقطة.
      expect(numbers.contains(2), isFalse);
      expect(numbers.contains(11), isFalse);
      // آية قصيرة تشارك كلمة نادرة (مسار الاحتياط في hasSimilar)
      // — أقصر من حد القوة، بلا نقطة.
      expect(numbers.contains(9), isFalse);
      expect(numbers.contains(10), isFalse);
      expect(numbers.length, 2);
    });

    test('hasStrongSimilar يميّز القوي عن الضعيف مباشرة', () {
      final data = _sampleData();
      final service = MutashabihatService.instanceFor(data);
      final page = data.pages[1]!;
      final byNumber = {for (final a in page) a.number: a};

      expect(service.hasStrongSimilar(byNumber[1]!), isTrue);
      expect(service.hasStrongSimilar(byNumber[8]!), isTrue);
      // ٥ كلمات مشتركة فقط.
      expect(service.hasStrongSimilar(byNumber[2]!), isFalse);
      expect(service.hasStrongSimilar(byNumber[11]!), isFalse);
      // كلمة نادرة مشتركة فقط.
      expect(service.hasStrongSimilar(byNumber[9]!), isFalse);
      expect(service.hasStrongSimilar(byNumber[10]!), isFalse);
      // وللتأكيد: الضعيف ما زال «شبيهاً» بالتعريف العام، لكنه
      // ليس قوياً — فالنقطة أضيق من ورقة المتشابهات عمداً.
      expect(service.hasSimilar(byNumber[2]!), isTrue);
      expect(service.hasSimilar(byNumber[9]!), isTrue);
    });

    test('الاستدعاء الثاني لنفس الصفحة يعيد النتيجة المحفوظة نفسها', () {
      final data = _sampleData();
      final page = data.pages[1]!;
      final first = mutashabihatAyahNumbers(data, page);
      final second = mutashabihatAyahNumbers(data, page);
      expect(identical(first, second), isTrue);
    });
  });

  group('mutashabihatAyahNumbers — ملف البيانات الفعلي', () {
    test('صفحة 2 (البقرة): النقطة فقط لآيات لها متشابهات قوية',
        () async {
      final raw = await File('assets/data/quran.json').readAsString();
      final data = parseQuranJson(raw);
      final page = data.pages[2]!;
      final numbers = mutashabihatAyahNumbers(data, page);
      final service = MutashabihatService.instanceFor(data);

      expect(numbers.isNotEmpty, isTrue);
      // أضيق من التعريف العام: بعض آيات الصفحة بلا نقطة الآن.
      expect(numbers.length, lessThan(page.length));
      for (final ayah in page) {
        // المجموعة تطابق hasStrongSimilar تماماً في الاتجاهين.
        expect(
          numbers.contains(ayah.number),
          service.hasStrongSimilar(ayah),
        );
      }
      // البسملة ترويسة وليست آية: لا رقم لها في المجموعة، وهي
      // أصلاً ليست ضمن آيات الصفحة.
      expect(data.surah(2).basmala, isNotNull);
      expect(
        page.any((a) => a.text == data.surah(2).basmala),
        isFalse,
      );
    });

    test('الأداء: أول حساب للصفحة ثم استدعاء مخزّن', () async {
      final raw = await File('assets/data/quran.json').readAsString();
      final data = parseQuranJson(raw);
      // الصفحة 604 (سور قصيرة) — أكثر الصفحات آيات قصيرة، أي
      // أسوأ حالة لمسار الاحتياط في خدمة المتشابهات.
      final page = data.pages[604]!;

      final firstWatch = Stopwatch()..start();
      final first = mutashabihatAyahNumbers(data, page);
      firstWatch.stop();

      final cachedWatch = Stopwatch()..start();
      final second = mutashabihatAyahNumbers(data, page);
      cachedWatch.stop();

      expect(identical(first, second), isTrue);
      // أول حساب يشمل بناء فهرس العبارات الثلاثية كاملاً مرة
      // واحدة؛ يجب أن يبقى ضمن حدود معقولة لفتح صفحة.
      expect(firstWatch.elapsedMilliseconds, lessThan(10000));
      // الاستدعاء المخزّن (إعادة بناء الصفحة) شبه فوري.
      expect(cachedWatch.elapsedMilliseconds, lessThan(100));
    });
  });

  group('MutashabihatDot — الويدجت', () {
    testWidgets('النقطة دائرة زرقاء 6×6', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MutashabihatDot())),
      );
      final circleFinder = find.descendant(
        of: find.byType(MutashabihatDot),
        matching: find.byType(Container),
      );
      final container = tester.widget<Container>(circleFinder);
      // الدائرة نفسها 6×6 (قيود الحاوية؛ الصندوق الخارجي أوسع
      // بهامش 2 بعدها).
      expect(container.constraints!.maxWidth, 6);
      expect(container.constraints!.maxHeight, 6);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, MutashabihatDot.dotColor);
      expect(decoration.shape, BoxShape.circle);
    });

    testWidgets('span النقطة يحمل الويدجت نفسه', (tester) async {
      expect(mutashabihatDotSpan.child, isA<MutashabihatDot>());
      expect(
        mutashabihatDotSpan.alignment,
        PlaceholderAlignment.middle,
      );
    });
  });
}
