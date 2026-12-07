import 'package:shared_preferences/shared_preferences.dart';

/// تقدّم الاختبار اليومي المحلي (SharedPreferences).
///
/// يحفظ تاريخ آخر اختبار يومي مكتمل وعدد أسئلته، ليعرض التطبيق
/// تذكيراً لطيفاً إن لم يُراجَع اليوم بعد. بلا إنترنت وبلا حساب.
class DailyReviewStore {
  DailyReviewStore._();
  static final DailyReviewStore instance = DailyReviewStore._();

  static const String _lastDateKey = 'hifz_daily_review_last_date_v1';
  static const String _lastCountKey = 'hifz_daily_review_last_count_v1';
  static const String _lastScoreKey = 'hifz_daily_review_last_score_v1';
  static const String _reminderEnabledKey = 'hifz_daily_review_reminder_v1';

  /// هل تذكير المراجعة اليومي (إشعار ٨ مساءً) مفعّل؟
  Future<bool> reviewReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_reminderEnabledKey) ?? false;
  }

  Future<void> setReviewReminderEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reminderEnabledKey, enabled);
  }

  /// تاريخ آخر اختبار يومي مكتمل (yyyy-MM-dd) أو null.
  Future<String?> lastReviewDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastDateKey);
  }

  /// هل أُكمل اختبار اليوم بالفعل؟
  Future<bool> reviewedToday() async {
    final last = await lastReviewDate();
    if (last == null) return false;
    final today = DateTime.now();
    final todayKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return last == todayKey;
  }

  /// آخر نتيجة محفوظة: (عدد الأسئلة، عدد الصحيحات).
  Future<(int, int)> lastResult() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      prefs.getInt(_lastCountKey) ?? 0,
      prefs.getInt(_lastScoreKey) ?? 0,
    );
  }

  /// يحفظ نتيجة اختبار يومي مكتمل.
  Future<void> saveCompleted({
    required int total,
    required int score,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now();
    final todayKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await prefs.setString(_lastDateKey, todayKey);
    await prefs.setInt(_lastCountKey, total);
    await prefs.setInt(_lastScoreKey, score);
  }
}
