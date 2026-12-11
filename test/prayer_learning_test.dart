import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/prayer_learning/data/prayer_learning_data.dart';

void main() {
  group('prayer learning steps', () {
    test('has 15 steps in order, from takbir to salam', () {
      expect(prayerSteps.length, 15);
      expect(prayerSteps.first.id, 'takbir');
      expect(prayerSteps.last.id, 'salam');
    });

    test('step ids are unique and every step has text and a pose', () {
      final ids = prayerSteps.map((s) => s.id).toSet();
      expect(ids.length, prayerSteps.length);
      for (final step in prayerSteps) {
        expect(step.title.isNotEmpty, isTrue, reason: step.id);
        expect(step.description.isNotEmpty, isTrue, reason: step.id);
        expect(step.dhikr.isNotEmpty, isTrue, reason: step.id);
        expect(step.tip.isNotEmpty, isTrue, reason: step.id);
        expect(step.pillar.isNotEmpty, isTrue, reason: step.id);
        expect(step.rakah, isIn(<int>[1, 2]), reason: step.id);
        expect(step.holdSeconds, greaterThan(0), reason: step.id);
      }
    });

    test('timeline fractions cover the whole lesson in order', () {
      expect(prayerSteps.first.startFraction, 0);
      expect(prayerSteps.last.endFraction, 1);
      for (var i = 0; i < prayerSteps.length; i++) {
        final step = prayerSteps[i];
        expect(step.startFraction, lessThan(step.endFraction));
        if (i > 0) {
          expect(
            step.startFraction,
            prayerSteps[i - 1].endFraction,
            reason: step.id,
          );
        }
      }
    });

    test('sujud steps name the seven limbs', () {
      for (final step in prayerSteps
          .where((s) => s.id == 'sujud' || s.id == 'sujud-2')) {
        expect(step.highlights, contains('الجبهة والأنف'));
        expect(step.highlights, contains('الكفان'));
        expect(step.highlights, contains('الركبتان'));
        expect(step.highlights, contains('أطراف القدمين'));
      }
    });

    test('ruku step puts hands on knees with a level back', () {
      final ruku = prayerSteps.firstWhere((s) => s.id == 'ruku-hands');
      expect(ruku.highlights, contains('الكفان على الركبتين'));
      expect(ruku.highlights, contains('الظهر مستوٍ'));
      expect(ruku.pose.torsoLeanDeg, greaterThan(60));
    });

    test('takbir raises the hands to the ears', () {
      final takbir = prayerSteps.firstWhere((s) => s.id == 'takbir');
      expect(takbir.pose.shoulderDeg, greaterThan(150));
      expect(takbir.highlights, contains('الإبهامان عند شحمتي الأذنين'));
    });

    test('tashahhud points with the index finger', () {
      final tashahhud =
          prayerSteps.firstWhere((s) => s.id == 'tashahhud');
      expect(tashahhud.highlights, contains('الإشارة بالسبابة'));
    });

    test('movements after ruku are present', () {
      final ids = prayerSteps.map((s) => s.id).toSet();
      expect(
        ids,
        containsAll(<String>[
          'rise-ruku',
          'standing-after-ruku',
          'sujud-descent',
          'sujud',
          'sit-between',
          'sujud-2',
          'rise-second',
          'tashahhud',
          'salam',
        ]),
      );
    });
  });

  group('prayer pillars', () {
    test('has 18 pillars, numbered 1..18, each linked to a real step', () {
      expect(prayerPillars.length, 18);
      final stepIds = prayerSteps.map((s) => s.id).toSet();
      for (var i = 0; i < prayerPillars.length; i++) {
        final pillar = prayerPillars[i];
        expect(pillar.number, i + 1);
        expect(pillar.title.isNotEmpty, isTrue);
        expect(pillar.explanation.isNotEmpty, isTrue);
        expect(stepIds, contains(pillar.stepId), reason: pillar.title);
      }
    });

    test('both taslims and both sujuds are separate pillars', () {
      final titles = prayerPillars.map((p) => p.title).toList();
      expect(titles, contains('التسليمة الأولى — إلى اليمين'));
      expect(titles, contains('التسليمة الثانية — إلى اليسار'));
      expect(titles, contains('السجود الأول على الأعضاء السبعة'));
      expect(titles, contains('السجدة الثانية على الأعضاء السبعة'));
    });
  });

  group('preparation and summary', () {
    test('six pre-prayer items, six mistakes, nine summary points', () {
      expect(prePrayerItems.length, 6);
      expect(prayerMistakes.length, 6);
      expect(prayerSummaryFlow.length, 9);
      expect(prayerSummaryFlow.first, 'التكبير');
      expect(prayerSummaryFlow.last, 'التسليم');
      for (final item in prePrayerItems) {
        expect(item.title.isNotEmpty, isTrue);
        expect(item.detail.isNotEmpty, isTrue);
      }
      for (final mistake in prayerMistakes) {
        expect(mistake.mistake.isNotEmpty, isTrue);
        expect(mistake.correction.isNotEmpty, isTrue);
      }
    });
  });

  group('PrayerPose.lerp', () {
    test('interpolates between two poses', () {
      final mid = PrayerPose.lerp(
        PrayerPose.standing,
        PrayerPose.ruku,
        0.5,
      );
      expect(
        mid.torsoLeanDeg,
        (PrayerPose.standing.torsoLeanDeg + PrayerPose.ruku.torsoLeanDeg) / 2,
      );
      expect(
        PrayerPose.lerp(PrayerPose.standing, PrayerPose.ruku, 0).torsoLeanDeg,
        PrayerPose.standing.torsoLeanDeg,
      );
      expect(
        PrayerPose.lerp(PrayerPose.standing, PrayerPose.ruku, 1).torsoLeanDeg,
        PrayerPose.ruku.torsoLeanDeg,
      );
    });
  });
}
