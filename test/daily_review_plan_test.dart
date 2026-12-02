import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/daily_review_plan.dart';

void main() {
  group('DailyReviewPlanBuilder', () {
    final now = DateTime(2026, 12, 2, 10);

    ReviewCandidate candidate(
      String id, {
      int streak = 0,
      DateTime? next,
    }) =>
        ReviewCandidate(
          mistakeId: id,
          surahId: 1,
          ayahNumber: 1,
          page: 1,
          wordIndex: 0,
          wordText: 'كلمة',
          consecutiveCorrect: streak,
          nextReviewAt: next,
        );

    test('unscheduled mistakes are due immediately', () {
      final plan = DailyReviewPlanBuilder.build(
        [candidate('a')],
        now: now,
      );
      expect(plan.dueCount, 1);
      expect(plan.due.first.mistakeId, 'a');
    });

    test('due mistakes come before upcoming ones, oldest first', () {
      final plan = DailyReviewPlanBuilder.build(
        [
          candidate('future', next: DateTime(2026, 12, 5)),
          candidate('old', next: DateTime(2026, 11, 30)),
          candidate('today', next: DateTime(2026, 12, 2)),
        ],
        now: now,
      );
      expect(plan.due.map((c) => c.mistakeId).toList(), ['old', 'today']);
      expect(plan.upcomingCount, 1);
    });

    test('mastered mistakes (3 in a row) are excluded', () {
      final plan = DailyReviewPlanBuilder.build(
        [candidate('done', streak: 3)],
        now: now,
      );
      expect(plan.isEmpty, isTrue);
    });

    test('review intervals grow: 1 day, then 3 days, then mastered', () {
      expect(
        DailyReviewPlanBuilder.nextReviewAfterCorrect(
          consecutiveCorrect: 1,
          from: now,
        ),
        DateTime(2026, 12, 3),
      );
      expect(
        DailyReviewPlanBuilder.nextReviewAfterCorrect(
          consecutiveCorrect: 2,
          from: now,
        ),
        DateTime(2026, 12, 5),
      );
      expect(
        DailyReviewPlanBuilder.nextReviewAfterCorrect(
          consecutiveCorrect: 3,
          from: now,
        ),
        isNull,
      );
      expect(
        DailyReviewPlanBuilder.nextReviewAfterWrong(now),
        DateTime(2026, 12, 3),
      );
    });

    test('due list respects the limit', () {
      final plan = DailyReviewPlanBuilder.build(
        List.generate(15, (i) => candidate('m$i')),
        now: now,
        limit: 10,
      );
      expect(plan.dueCount, 10);
    });
  });
}
