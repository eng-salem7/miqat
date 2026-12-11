import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/prayer_learning/data/prayer_learning_data.dart';
import 'package:miqat/features/prayer_learning/presentation/widgets/prayer_figure.dart';
import 'package:miqat/features/prayer_learning/presentation/widgets/prayer_figure_3d.dart';

void main() {
  group('Vec3 math', () {
    test('cross product and rotation around Y', () {
      const x = Vec3(1, 0, 0);
      const y = Vec3(0, 1, 0);
      final z = x.cross(y);
      expect(z.x, closeTo(0, 1e-9));
      expect(z.y, closeTo(0, 1e-9));
      expect(z.z, closeTo(1, 1e-9));
      final rotated = x.rotateY(-math.pi / 2);
      expect(rotated.x, closeTo(0, 1e-9));
      expect(rotated.z, closeTo(1, 1e-9));
    });

    test('dot product distinguishes perpendicular vectors', () {
      expect(const Vec3(1, 0, 0).dot(const Vec3(0, 1, 0)), 0);
      expect(const Vec3(1, 0, 0).dot(const Vec3(1, 0, 0)), 1);
    });
  });

  group('3D prayer figure model', () {
    test('builds a closed low-poly mesh: 194 triangles', () {
      final model = buildPrayerFigure3D(PrayerPose.standing);
      expect(model.triangles.length, 194);
      for (final tri in model.triangles) {
        // كل مثلث غير منحل (له مساحة).
        expect(tri.normal.length, greaterThan(0.5));
      }
    });

    test('exposes joints for highlights', () {
      final model = buildPrayerFigure3D(PrayerPose.sujud);
      for (final key in <String>['head', 'hand', 'knee', 'foot', 'shoulder']) {
        expect(model.joints.containsKey(key), isTrue, reason: key);
      }
    });

    test('sujud is lower than standing, head drops with the body', () {
      final standing = buildPrayerFigure3D(PrayerPose.standing);
      final sujud = buildPrayerFigure3D(PrayerPose.sujud);
      expect(
        sujud.joints['head']!.y,
        lessThan(standing.joints['head']!.y),
      );
      expect(
        sujud.joints['shoulder']!.y,
        lessThan(standing.joints['shoulder']!.y),
      );
    });

    test('ruku leans the torso forward, takbir raises the hand', () {
      final ruku = buildPrayerFigure3D(PrayerPose.ruku);
      final standing = buildPrayerFigure3D(PrayerPose.standing);
      expect(ruku.joints['head']!.x, greaterThan(standing.joints['head']!.x));
      final takbir = buildPrayerFigure3D(PrayerPose.takbir);
      expect(takbir.joints['hand']!.y, greaterThan(standing.joints['hand']!.y));
    });

    test('salam turns the head sideways', () {
      final salam = buildPrayerFigure3D(PrayerPose.salam);
      final sitting = buildPrayerFigure3D(PrayerPose.sitting);
      expect(
        (salam.joints['head']! - sitting.joints['head']!).length,
        greaterThan(0.01),
      );
    });

    test('every step pose builds a valid model', () {
      for (final step in prayerSteps) {
        final model = buildPrayerFigure3D(step.pose);
        expect(model.triangles.length, 194, reason: step.id);
        expect(model.joints['head']!.y, greaterThan(0), reason: step.id);
      }
    });
  });

  group('3D camera', () {
    test('forView gives distinct cameras for side/front/top', () {
      final side = PrayerCamera3D.forView(PrayerCameraView.side);
      final front = PrayerCamera3D.forView(PrayerCameraView.front);
      final top = PrayerCamera3D.forView(PrayerCameraView.top);
      expect(front.yaw, closeTo(-math.pi / 2, 1e-9));
      expect(side.yaw, 0);
      expect(top.pitch, greaterThan(side.pitch));
    });

    test('front view shows forward displacement, side view does not', () {
      const size = Size(300, 300);
      final forward = const Vec3(0.5, 1.0, 0);
      final origin = const Vec3(0, 1.0, 0);
      final side = PrayerCamera3D.forView(PrayerCameraView.side);
      final front = PrayerCamera3D.forView(PrayerCameraView.front);
      final (sideX, _, _) = side.project(forward, size);
      final (sideX0, _, _) = side.project(origin, size);
      final (frontX, _, _) = front.project(forward, size);
      final (frontX0, _, _) = front.project(origin, size);
      // في المنظر الجانبي تظهر الإزاحة الأمامية أفقياً، وفي الأمامي تختفي
      // (تصبح عمقاً نحو الكاميرا).
      expect((sideX - sideX0).abs(), greaterThan(20));
      expect((frontX - frontX0).abs(), lessThan(1));
    });

    test('projection puts nearer points larger on screen', () {
      const size = Size(300, 300);
      final camera = PrayerCamera3D.forView(PrayerCameraView.side);
      final (nearX, _, nearDepth) =
          camera.project(const Vec3(0.3, 1.0, 0.8), size);
      final (farX, _, farDepth) =
          camera.project(const Vec3(0.3, 1.0, -0.8), size);
      expect(nearDepth, lessThan(farDepth));
      expect(nearX, isNot(farX));
    });
  });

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
}
