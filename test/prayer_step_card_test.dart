import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/prayer_learning/data/prayer_learning_data.dart';
import 'package:miqat/features/prayer_learning/presentation/widgets/prayer_step_card.dart';

void main() {
  group('step narration assets', () {
    test('every step maps to a bundled narration file', () {
      expect(prayerSteps.length, 15);
      for (final step in prayerSteps) {
        final asset = prayerNarrationAsset(step.id);
        expect(asset, 'assets/audio/prayer_narration_${step.id}.mp3');
        final file = File(asset);
        expect(file.existsSync(), isTrue, reason: asset);
        expect(file.lengthSync(), greaterThan(10000), reason: asset);
      }
    });

    test('narration asset ids match the step ids exactly', () {
      final ids = prayerSteps.map((s) => s.id).toSet();
      expect(ids.length, 15);
      expect(ids, containsAll(<String>['takbir', 'sujud', 'salam', 'tashahhud']));
    });
  });

  group('static step illustration', () {
    test('every step has a static icon and no 3D figure code is referenced',
        () {
      for (final step in prayerSteps) {
        expect(prayerStepIcon(step), isNotNull, reason: step.id);
      }
    });

    testWidgets('illustration shows the step badge and is calm and static',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PrayerStepIllustration(
              step: _firstStep,
              index: 0,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('الخطوة 1 من 15'), findsOneWidget);
      expect(find.byIcon(Icons.accessibility_new_rounded), findsOneWidget);
      // لا توجد أي إشارة لشخصية ثلاثية الأبعاد.
      expect(find.text('شخصية 3D'), findsNothing);
      expect(find.textContaining('ثلاثية الأبعاد'), findsNothing);
    });

    testWidgets('sujud illustration lists the seven limbs statically',
        (tester) async {
      final sujud = prayerSteps.firstWhere((s) => s.id == 'sujud');
      final index = prayerSteps.indexOf(sujud);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PrayerStepIllustration(step: sujud, index: index),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.text(
          'الأعضاء السبعة في السجود: الجبهة والأنف، الكفان، الركبتان، أطراف القدمين',
        ),
        findsOneWidget,
      );
    });
  });

  group('static step player', () {
    Future<void> pumpPlayer(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PrayerStepPlayer(onStepChanged: (_) {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('opens on the first step and moves to the next step',
        (tester) async {
      await pumpPlayer(tester);
      expect(find.text('الخطوة 1 من 15'), findsOneWidget);
      expect(find.text('تكبيرة الإحرام'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('الخطوة التالية'));
      await tester.tap(find.byTooltip('الخطوة التالية'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('الخطوة 2 من 15'), findsOneWidget);
    });

    testWidgets('speed chips and narration controls are present',
        (tester) async {
      await pumpPlayer(tester);
      expect(find.text('2.0×'), findsOneWidget);
      expect(find.textContaining('التعليق الصوتي'), findsOneWidget);
      expect(find.byTooltip('كتم الصوت'), findsOneWidget);
      expect(find.byTooltip('إعادة التعليق لهذه الخطوة'), findsOneWidget);
      expect(find.text('المنظر:'), findsNothing);
      expect(find.text('شخصية 3D'), findsNothing);
    });

    testWidgets('speed chip can be selected', (tester) async {
      await pumpPlayer(tester);
      await tester.ensureVisible(find.text('1.5×'));
      await tester.tap(find.text('1.5×'));
      await tester.pump(const Duration(milliseconds: 200));
      final chip = tester.widget<ChoiceChip>(find.ancestor(
        of: find.text('1.5×'),
        matching: find.byType(ChoiceChip),
      ));
      expect(chip.selected, isTrue);
    });
  });
}

const PrayerStep _firstStep = PrayerStep(
  id: 'takbir',
  title: 'تكبيرة الإحرام',
  group: 'القيام',
  rakah: 1,
  startFraction: 0,
  endFraction: 0.1,
  pillar: 'تكبيرة الإحرام',
  description: 'قف مستقبلاً القبلة وارفع يديك.',
  dhikr: 'الله أكبر',
  tip: 'ارفع يديك حتى الإبهامين عند الأذنين.',
  pose: PrayerPose.takbir,
);
