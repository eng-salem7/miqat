import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_review_store.dart';

/// إحصاءات التزام الحفظ والمراجعة ليوم واحد.
class HifzActivityStats {
  const HifzActivityStats({
    required this.currentStreak,
    required this.totalDays,
    required this.todayAyahs,
    required this.dailyGoal,
    required this.activeDates,
  });

  /// أيام متتالية تنتهي اليوم (أو أمس إن لم يُسجَّل نشاط اليوم بعد).
  final int currentStreak;

  /// إجمالي أيام النشاط المسجلة.
  final int totalDays;

  /// آيات اليوم المسجلة (أسئلة الاختبار اليومي + سور حُدّثت حالتها).
  final int todayAyahs;

  /// الهدف اليومي بالآيات.
  final int dailyGoal;

  /// تواريخ أيام النشاط (yyyy-MM-dd).
  final Set<String> activeDates;

  double get todayProgress =>
      dailyGoal <= 0 ? 0 : (todayAyahs / dailyGoal).clamp(0.0, 1.0);

  bool get goalReached => todayAyahs >= dailyGoal && dailyGoal > 0;
}

/// سجل نشاط الحفظ والمراجعة اليومي (SharedPreferences، أوفلاين).
///
/// تُسجَّل الأيام عند إتمام الاختبار اليومي وعند تحديث حالة حفظ
/// سورة، ويُبنى عليها تقويم الالتزام (أيام متتالية + إجمالي الأيام)
/// والهدف اليومي بحلقة تقدّم. يُستورد تاريخ آخر اختبار يومي قديم
/// (من [DailyReviewStore]) كبذرة أولى حتى لا يبدأ العداد من صفر
/// لمن راجع قبل هذه الميزة.
class HifzActivityStore {
  HifzActivityStore._();
  static final HifzActivityStore instance = HifzActivityStore._();

  static const String _datesKey = 'hifz_activity_dates_v1';
  static const String _ayahsKey = 'hifz_activity_ayahs_v1';
  static const String _goalKey = 'hifz_daily_goal_v1';

  /// الهدف اليومي الافتراضي بالآيات.
  static const int defaultGoal = 5;

  /// يُخطر المستمعين عند تسجيل نشاط أو تغيير الهدف.
  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);

  Set<String>? _datesCache;
  Map<String, int>? _ayahsCache;

  static String dateKey(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Future<void> _ensureLoaded() async {
    if (_datesCache != null && _ayahsCache != null) return;
    final prefs = await SharedPreferences.getInstance();
    final rawDates = prefs.getString(_datesKey);
    final dates = <String>{};
    if (rawDates != null && rawDates.isNotEmpty) {
      try {
        dates.addAll(
          (json.decode(rawDates) as List).map((e) => e.toString()),
        );
      } catch (_) {}
    }
    final rawAyahs = prefs.getString(_ayahsKey);
    final ayahs = <String, int>{};
    if (rawAyahs != null && rawAyahs.isNotEmpty) {
      try {
        final decoded = json.decode(rawAyahs) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          ayahs[entry.key] = (entry.value as num).toInt();
        }
      } catch (_) {}
    }
    // بذرة من السجل القديم: إن لم يوجد أي نشاط مسجّل، خذ تاريخ
    // آخر اختبار يومي مكتمل كيوم نشاط واحد.
    if (dates.isEmpty) {
      final lastReview = await DailyReviewStore.instance.lastReviewDate();
      if (lastReview != null) {
        dates.add(lastReview);
        final prefs2 = await SharedPreferences.getInstance();
        await prefs2.setString(_datesKey, json.encode(dates.toList()));
      }
    }
    _datesCache = dates;
    _ayahsCache = ayahs;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_datesKey, json.encode(_datesCache!.toList()));
    await prefs.setString(_ayahsKey, json.encode(_ayahsCache!));
  }

  /// يسجّل نشاط اليوم (حفظ أو مراجعة). [ayahs] عدد الآيات في النشاط.
  Future<void> recordActivity({int ayahs = 1}) async {
    await _ensureLoaded();
    final today = dateKey(DateTime.now());
    _datesCache!.add(today);
    _ayahsCache![today] = (_ayahsCache![today] ?? 0) + ayahs;
    await _save();
    changeNotifier.value++;
  }

  /// الهدف اليومي بالآيات (افتراضي ٥).
  Future<int> getDailyGoal() async {
    final prefs = await SharedPreferences.getInstance();
    final goal = prefs.getInt(_goalKey);
    if (goal == null || goal < 1) return defaultGoal;
    return goal;
  }

  Future<void> setDailyGoal(int goal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_goalKey, goal.clamp(1, 100));
    changeNotifier.value++;
  }

  /// إحصاءات الالتزام الحالية.
  Future<HifzActivityStats> getStats() async {
    await _ensureLoaded();
    final goal = await getDailyGoal();
    final today = DateTime.now();
    final todayKey = dateKey(today);
    final dates = _datesCache!;

    // الأيام المتتالية: ابدأ من اليوم، وإن لم يُسجَّل اليوم بعد
    // فابدأ من أمس (فلا ينكسر الالتزام قبل أول نشاط في اليوم).
    var streak = 0;
    var cursor = dates.contains(todayKey)
        ? DateTime(today.year, today.month, today.day)
        : DateTime(today.year, today.month, today.day - 1);
    while (dates.contains(dateKey(cursor))) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    return HifzActivityStats(
      currentStreak: streak,
      totalDays: dates.length,
      todayAyahs: _ayahsCache![todayKey] ?? 0,
      dailyGoal: goal,
      activeDates: Set<String>.from(dates),
    );
  }
}
