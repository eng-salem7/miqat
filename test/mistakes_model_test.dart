import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

void main() {
  group('HifzMistake (extended model)', () {
    test('round-trips the new fields through JSON', () {
      final mistake = HifzMistake(
        id: '1_1_0',
        surahId: 1,
        surahName: 'الفاتحة',
        ayahNumber: 1,
        page: 1,
        wordIndex: 0,
        wordText: 'بِسْمِ',
        timestamp: DateTime(2026, 12, 2, 10),
        type: HifzMistakeType.substituted,
        spokenText: 'العالمين',
        tajweedNote: 'قلقلة: اضطراب الصوت.',
        consecutiveCorrect: 2,
        nextReviewAt: DateTime(2026, 12, 5),
        lastReviewedAt: DateTime(2026, 12, 2),
      );

      final restored = HifzMistake.fromJson(mistake.toJson());
      expect(restored.type, HifzMistakeType.substituted);
      expect(restored.spokenText, 'العالمين');
      expect(restored.tajweedNote, contains('قلقلة'));
      expect(restored.consecutiveCorrect, 2);
      expect(restored.nextReviewAt, DateTime(2026, 12, 5));
      expect(restored.lastReviewedAt, DateTime(2026, 12, 2));
    });

    test('old JSON without the new fields parses with safe defaults', () {
      final restored = HifzMistake.fromJson({
        'id': 'old_1',
        'surahId': 2,
        'surahName': '',
        'ayahNumber': 255,
        'page': 42,
        'wordIndex': 3,
        'wordText': 'اللَّهُ',
        'timestamp': '2026-11-02T10:00:00.000',
      });
      expect(restored.type, HifzMistakeType.unknown);
      expect(restored.spokenText, '');
      expect(restored.tajweedNote, '');
      expect(restored.consecutiveCorrect, 0);
      expect(restored.nextReviewAt, isNull);
      expect(restored.lastReviewedAt, isNull);
    });

    test('audioPath round-trips, and old JSON defaults to empty', () {
      final mistake = HifzMistake(
        id: '1_1_0',
        surahId: 1,
        surahName: 'الفاتحة',
        ayahNumber: 1,
        page: 1,
        wordIndex: 0,
        wordText: 'بِسْمِ',
        timestamp: DateTime(2026, 12, 2, 10),
        audioPath: '/docs/miqat_hifz_recordings/tasmee_s1_1.m4a',
      );
      final restored = HifzMistake.fromJson(mistake.toJson());
      expect(restored.audioPath,
          '/docs/miqat_hifz_recordings/tasmee_s1_1.m4a');
      expect(restored.copyWith(spokenText: 'بسم').audioPath,
          '/docs/miqat_hifz_recordings/tasmee_s1_1.m4a');
      final old = HifzMistake.fromJson({
        'id': 'old_1',
        'surahId': 1,
        'surahName': '',
        'ayahNumber': 1,
        'page': 1,
        'wordIndex': 0,
        'wordText': 'بِسْمِ',
        'timestamp': '2026-11-02T10:00:00.000',
      });
      expect(old.audioPath, '');
    });

    test('mistake type labels are Arabic', () {
      expect(HifzMistakeType.substituted.label, 'كلمة مبدّلة');
      expect(HifzMistakeType.skipped.label, 'كلمة متخطاة');
      expect(HifzMistakeType.fromString('skipped'),
          HifzMistakeType.skipped);
      expect(HifzMistakeType.fromString('bogus'),
          HifzMistakeType.unknown);
    });

    test('copyWith preserves the review streak by default', () {
      final original = HifzMistake(
        id: '1_2_1',
        surahId: 1,
        surahName: 'الفاتحة',
        ayahNumber: 2,
        page: 1,
        wordIndex: 1,
        wordText: 'الْحَمْدُ',
        timestamp: DateTime(2026, 12, 2),
        consecutiveCorrect: 2,
      );
      final updated = original.copyWith(spokenText: 'الحمد');
      expect(updated.consecutiveCorrect, 2);
      expect(updated.spokenText, 'الحمد');
      expect(updated.id, '1_2_1');
    });
  });
}
