/// منطق التكرار المتباعد للاختبار اليومي — خالص (Pure Dart).
///
/// يحدد أي أخطاء مسجلة مستحقة للمراجعة اليوم، ومتى تُراجع المرة
/// القادمة بعد كل إجابة. لا يعتمد على Flutter ولا على أي تخزين،
/// فيُختبر مباشرة ويُعاد استخدامه من [MistakesStore] ومن شاشة
/// الاختبار اليومي.
///
/// الفكرة (بأسلوب مسبار): الخطأ يعود سؤالاً في الأيام التالية، ويزول
/// حين يصيب فيه المستخدم ثلاث مرات متتالية.
class ReviewCandidate {
  const ReviewCandidate({
    required this.mistakeId,
    required this.surahId,
    required this.ayahNumber,
    required this.page,
    required this.wordIndex,
    required this.wordText,
    required this.consecutiveCorrect,
    this.nextReviewAt,
  });

  /// معرّف الخطأ في [MistakesStore].
  final String mistakeId;
  final int surahId;
  final int ayahNumber;
  final int page;
  final int wordIndex;
  final String wordText;

  /// عدد الإجابات الصحيحة المتتالية على هذا الخطأ (0-2، فعند 3 يُتقن).
  final int consecutiveCorrect;

  /// موعد المراجعة القادمة، أو null إن لم يُجدول بعد (يُعامل مستحقاً).
  final DateTime? nextReviewAt;
}

/// خطة مراجعة يومية واحدة.
class DailyReviewPlan {
  const DailyReviewPlan({
    required this.due,
    required this.upcomingCount,
    required this.masteredTodayCount,
  });

  /// الأخطاء المستحقة اليوم، مرتبة: الأقدم موعداً أولاً، ثم الأقل إتقاناً.
  final List<ReviewCandidate> due;

  /// عدد الأخطاء غير المستحقة بعد (ستعود في أيام قادمة).
  final int upcomingCount;

  /// عدد الأخطاء التي أُتقنت (3 صحيحات متتالية) — تُحسب خارج هذه الخطة.
  final int masteredTodayCount;

  bool get isEmpty => due.isEmpty;
  int get dueCount => due.length;
}

/// فواصل التكرار المتباعد بالأيام بعد كل إجابة صحيحة متتالية.
///
/// بعد الصحيحة الأولى يُراجع بعد يوم، وبعد الثانية بعد 3 أيام،
/// وبعد الثالثة يُتقن الخطأ ويزول من السجل.
class DailyReviewPlanBuilder {
  DailyReviewPlanBuilder._();

  /// الفاصل بالأيام بعد الإجابة الصحيحة رقم [consecutiveCorrect].
  static int intervalDaysAfterCorrect(int consecutiveCorrect) {
    switch (consecutiveCorrect) {
      case 1:
        return 1;
      case 2:
        return 3;
      default:
        return 1;
    }
  }

  /// موعد المراجعة القادمة بعد إجابة صحيحة، أو null عند الإتقان (3).
  static DateTime? nextReviewAfterCorrect({
    required int consecutiveCorrect,
    required DateTime from,
  }) {
    if (consecutiveCorrect >= 3) return null;
    final days = intervalDaysAfterCorrect(consecutiveCorrect);
    return DateTime(from.year, from.month, from.day + days);
  }

  /// موعد المراجعة بعد إجابة خاطئة: غداً، مع تصفير سلسلة الصحيحات.
  static DateTime nextReviewAfterWrong(DateTime from) {
    return DateTime(from.year, from.month, from.day + 1);
  }

  /// يختار الأخطاء المستحقة من [all] في لحظة [now] (بحد أقصى [limit]).
  static DailyReviewPlan build(
    List<ReviewCandidate> all, {
    required DateTime now,
    int limit = 10,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final due = <ReviewCandidate>[];
    var upcoming = 0;

    for (final candidate in all) {
      if (candidate.consecutiveCorrect >= 3) continue;
      final next = candidate.nextReviewAt;
      if (next == null) {
        due.add(candidate);
      } else {
        final day = DateTime(next.year, next.month, next.day);
        if (!day.isAfter(today)) {
          due.add(candidate);
        } else {
          upcoming++;
        }
      }
    }

    due.sort((a, b) {
      final aDate = a.nextReviewAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.nextReviewAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final byDate = aDate.compareTo(bDate);
      if (byDate != 0) return byDate;
      return a.consecutiveCorrect.compareTo(b.consecutiveCorrect);
    });

    return DailyReviewPlan(
      due: due.length > limit ? due.sublist(0, limit) : due,
      upcomingCount: upcoming,
      masteredTodayCount: 0,
    );
  }
}
