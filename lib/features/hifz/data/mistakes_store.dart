import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/memorization_models.dart';
import 'daily_review_plan.dart';
import 'hifz_audio_recorder.dart';

/// عدّاد أخطاء يُخطر المستمعين عند كل تغيير، حتى إن لم يتغير العدد
/// نفسه (مثلاً عند تقدم سلسلة المراجعة). كان ValueNotifier، لكن
/// استدعاء notifyListeners() عليه من خارج ChangeNotifier مخالف
/// (notifyListeners محمية)، فصار ChangeNotifier خاصاً يُخطر دائماً
/// عند التعيين، مع refresh() للإخطار الصريح. الشاشات تستخدم
/// .value و.addListener/.removeListener كما قبل.
class MistakeCountNotifier extends ChangeNotifier {
  int _value = 0;
  int get value => _value;
  set value(int v) {
    _value = v;
    notifyListeners();
  }

  /// أخطر المستمعين دون تغيير العدد.
  void refresh() => notifyListeners();
}

/// Lightweight local store for interactive recitation mistakes (Module 2).
class MistakesStore {
  MistakesStore._();
  static final MistakesStore instance = MistakesStore._();

  static const String _key = 'hifz_mistakes_list_v1';

  /// Notifier to trigger real-time updates for mistake badge counts.
  final MistakeCountNotifier countNotifier = MistakeCountNotifier();

  List<HifzMistake>? _cache;

  /// Retrieves all recorded mistakes sorted from newest to oldest.
  Future<List<HifzMistake>> getMistakes() async {
    if (_cache != null) return List<HifzMistake>.from(_cache!);

    final prefs = await SharedPreferences.getInstance();
    final rawString = prefs.getString(_key);
    if (rawString == null || rawString.isEmpty) {
      _cache = [];
      countNotifier.value = 0;
      return [];
    }

    try {
      final List<dynamic> decoded = json.decode(rawString);
      final list = decoded
          .map((item) => HifzMistake.fromJson(item as Map<String, dynamic>))
          .toList();
      // Sort newest first
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _cache = list;
      countNotifier.value = list.length;
      return List<HifzMistake>.from(list);
    } catch (e) {
      debugPrint('MistakesStore: Failed to decode mistakes: $e');
      _cache = [];
      countNotifier.value = 0;
      return [];
    }
  }

  /// Adds a mistake to the log. Prevents exact duplicates for the same word.
  ///
  /// عند تكرار الخطأ نفسه تُحدَّث بياناته (النطق والنوع والملاحظة)
  /// مع الحفاظ على سلسلة الإجابات الصحيحة المتتالية وموعد المراجعة،
  /// فلا يُصفَّر تقدم المراجعة بمجرد تكرار الخطأ.
  Future<void> addMistake(HifzMistake mistake) async {
    final list = await getMistakes();

    // Check if word in this exact ayah is already logged
    final existingIndex = list.indexWhere((m) =>
        m.surahId == mistake.surahId &&
        m.ayahNumber == mistake.ayahNumber &&
        m.wordIndex == mistake.wordIndex);

    if (existingIndex >= 0) {
      final existing = list[existingIndex];
      list[existingIndex] = mistake.copyWith(
        consecutiveCorrect: existing.consecutiveCorrect,
        nextReviewAt: existing.nextReviewAt,
        lastReviewedAt: existing.lastReviewedAt,
      );
    } else {
      list.insert(0, mistake);
    }

    await _save(list);
  }

  /// يسجّل خطأ تسميع من محرك التسميع مع اسم السورة الصحيح ونوع الخطأ
  /// والكلمة المنطوقة وملاحظة التجويد. يجدول أول مراجعة له غداً.
  Future<void> recordRecitationMistake({
    required int surahId,
    required String surahName,
    required int ayahNumber,
    required int page,
    required int wordIndex,
    required String wordText,
    required HifzMistakeType type,
    String spokenText = '',
    String tajweedNote = '',
    String audioPath = '',
    int? editDistance,
  }) async {
    final now = DateTime.now();
    await addMistake(HifzMistake(
      id: '${surahId}_${ayahNumber}_$wordIndex',
      surahId: surahId,
      surahName: surahName,
      ayahNumber: ayahNumber,
      page: page,
      wordIndex: wordIndex,
      wordText: wordText,
      timestamp: now,
      type: type,
      spokenText: spokenText,
      tajweedNote: tajweedNote,
      audioPath: audioPath,
      editDistance: editDistance,
      consecutiveCorrect: 0,
      // مستحق للمراجعة في اليوم نفسه، ليستطيع المستخدم مراجعة أخطاء
      // جلسته فوراً في «الاختبار اليومي». بعد إجابة صحيحة يتباعد
      // الموعد (غداً، ثم بعد 3 أيام) عبر markCorrect.
      nextReviewAt: DateTime(now.year, now.month, now.day),
      lastReviewedAt: null,
    ));
  }

  /// يسجّل إجابة صحيحة على خطأ في المراجعة.
  ///
  /// يزيد سلسلة الصحيحات، ويجدول المراجعة القادمة بالتكرار المتباعد.
  /// عند 3 صحيحات متتالية يُتقن الخطأ ويُحذف من السجل، وتُعاد true.
  Future<bool> markCorrect(String id) async {
    final list = await getMistakes();
    final index = list.indexWhere((m) => m.id == id);
    if (index < 0) return false;

    final now = DateTime.now();
    final streak = list[index].consecutiveCorrect + 1;
    if (streak >= 3) {
      final audioPath = list[index].audioPath;
      list.removeAt(index);
      await _save(list);
      await HifzAudioRecorder.deleteIfUnreferenced(
        audioPath,
        list.map((m) => m.audioPath),
      );
      return true;
    }

    list[index] = list[index].copyWith(
      consecutiveCorrect: streak,
      lastReviewedAt: now,
      nextReviewAt: DailyReviewPlanBuilder.nextReviewAfterCorrect(
        consecutiveCorrect: streak,
        from: now,
      ),
    );
    await _save(list);
    return false;
  }

  /// يسجّل إجابة خاطئة على خطأ في المراجعة: تصفير السلسلة ومراجعة غداً.
  Future<void> markIncorrect(String id) async {
    final list = await getMistakes();
    final index = list.indexWhere((m) => m.id == id);
    if (index < 0) return;

    final now = DateTime.now();
    list[index] = list[index].copyWith(
      consecutiveCorrect: 0,
      lastReviewedAt: now,
      nextReviewAt: DailyReviewPlanBuilder.nextReviewAfterWrong(now),
    );
    await _save(list);
  }

  /// الأخطاء المستحقة للمراجعة اليوم (تكرار متباعد)، مرتبة حسب الخطة.
  Future<List<HifzMistake>> dueMistakes({DateTime? now}) async {
    final list = await getMistakes();
    final candidates = list
        .map((m) => ReviewCandidate(
              mistakeId: m.id,
              surahId: m.surahId,
              ayahNumber: m.ayahNumber,
              page: m.page,
              wordIndex: m.wordIndex,
              wordText: m.wordText,
              consecutiveCorrect: m.consecutiveCorrect,
              nextReviewAt: m.nextReviewAt,
            ))
        .toList();
    final plan = DailyReviewPlanBuilder.build(
      candidates,
      now: now ?? DateTime.now(),
      limit: list.length,
    );
    final dueIds = plan.due.map((c) => c.mistakeId).toSet();
    return list.where((m) => dueIds.contains(m.id)).toList();
  }

  /// Removes a single mistake by its unique ID ("تم الإتقان").
  /// يحذف ملف التسجيل الصوتي المرتبط به إن لم تعد أي أخطاء أخرى
  /// تشير إليه (عدة أخطاء من جلسة واحدة تشترك في الملف نفسه).
  Future<void> removeMistake(String id) async {
    final list = await getMistakes();
    final removed =
        list.where((m) => m.id == id).map((m) => m.audioPath).toList();
    list.removeWhere((m) => m.id == id);
    await _save(list);
    for (final path in removed) {
      await HifzAudioRecorder.deleteIfUnreferenced(
        path,
        list.map((m) => m.audioPath),
      );
    }
  }

  /// Removes all mistakes for a given Surah.
  Future<void> removeMistakesForSurah(int surahId) async {
    final list = await getMistakes();
    final removed = list
        .where((m) => m.surahId == surahId)
        .map((m) => m.audioPath)
        .toList();
    list.removeWhere((m) => m.surahId == surahId);
    await _save(list);
    for (final path in removed) {
      await HifzAudioRecorder.deleteIfUnreferenced(
        path,
        list.map((m) => m.audioPath),
      );
    }
  }

  /// Clears all recorded mistakes.
  Future<void> clearAll() async {
    final list = await getMistakes();
    final paths = list.map((m) => m.audioPath).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    _cache = [];
    countNotifier.value = 0;
    for (final path in paths) {
      await HifzAudioRecorder.deleteIfUnreferenced(path, const []);
    }
  }

  Future<void> _save(List<HifzMistake> list) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = list.map((m) => m.toJson()).toList();
    await prefs.setString(_key, json.encode(jsonList));
    _cache = List<HifzMistake>.from(list);
    countNotifier.value = list.length;
    // قد لا يتغير العدد (مثلاً عند تقدم سلسلة المراجعة)،
    // فأخطر المستمعين صراحةً ليُعاد تحميل القائمة.
    countNotifier.refresh();
  }
}
