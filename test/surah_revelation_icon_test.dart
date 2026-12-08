import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/quran/presentation/widgets/surah_revelation_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SurahRevelationIcon', () {
    testWidgets('السور المكية ترسم كعبة سوداء', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SurahRevelationIcon(isMeccan: true, size: 34),
          ),
        ),
      );

      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(SurahRevelationIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(paint.painter, isA<KaabaPainter>());
    });

    testWidgets('السور المدنية ترسم قبة خضراء', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SurahRevelationIcon(isMeccan: false, size: 34),
          ),
        ),
      );

      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(SurahRevelationIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(paint.painter, isA<GreenDomePainter>());
    });

    testWidgets('الأيقونة الصغيرة في سطر مكية/مدنية ترسم أيضاً', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SurahRevelationIcon(isMeccan: false, size: 14),
          ),
        ),
      );

      final sizedBox = tester.widget<SizedBox>(
        find.descendant(
          of: find.byType(SurahRevelationIcon),
          matching: find.byType(SizedBox),
        ),
      );
      expect(sizedBox.width, 14);
      expect(sizedBox.height, 14);
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(SurahRevelationIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(paint.painter, isA<GreenDomePainter>());
    });
  });

  group('ربط الأيقونة ببيانات السور الحقيقية (assets/data/quran.json)', () {
    late List<Map<String, dynamic>> surahs;

    setUpAll(() {
      final raw = File('assets/data/quran.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      surahs = (decoded['data']['surahs'] as List).cast<Map<String, dynamic>>();
    });

    test('عدد السور 114: 86 مكية و28 مدنية', () {
      expect(surahs.length, 114);
      expect(
        surahs.where((s) => s['revelationType'] == 'Meccan').length,
        86,
      );
      expect(
        surahs.where((s) => s['revelationType'] == 'Medinan').length,
        28,
      );
    });

    test('الفاتحة مكية → كعبة، والبقرة وآل عمران مدنية → قبة', () {
      expect(surahs[0]['revelationType'], 'Meccan'); // الفاتحة
      expect(surahs[1]['revelationType'], 'Medinan'); // البقرة
      expect(surahs[2]['revelationType'], 'Medinan'); // آل عمران
    });

    test('محمد والفتح والحجرات مدنية → قبة خضراء، وق مكية → كعبة', () {
      expect(surahs[46]['revelationType'], 'Medinan'); // محمد
      expect(surahs[47]['revelationType'], 'Medinan'); // الفتح
      expect(surahs[48]['revelationType'], 'Medinan'); // الحجرات
      expect(surahs[49]['revelationType'], 'Meccan'); // ق
    });
  });
}
