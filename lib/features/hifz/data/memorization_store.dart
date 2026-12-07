import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/memorization_models.dart';
import 'hifz_activity_store.dart';

/// Lightweight local store for 114 Surahs' memorization statuses using SharedPreferences.
class MemorizationStore {
  MemorizationStore._();
  static final MemorizationStore instance = MemorizationStore._();

  static const String _prefix = 'hifz_surah_status_';

  /// ValueNotifier to enable real-time reactive UI updates across the entire app.
  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);

  Map<int, MemorizationStatus>? _cache;

  /// Loads all 114 Surahs' statuses from SharedPreferences into memory.
  Future<Map<int, MemorizationStatus>> getAllStatuses() async {
    if (_cache != null) return Map<int, MemorizationStatus>.from(_cache!);

    final prefs = await SharedPreferences.getInstance();
    final map = <int, MemorizationStatus>{};

    for (int i = 1; i <= 114; i++) {
      final val = prefs.getString('$_prefix$i');
      map[i] = MemorizationStatus.fromString(val);
    }

    _cache = map;
    return Map<int, MemorizationStatus>.from(map);
  }

  /// Gets status of a single Surah.
  Future<MemorizationStatus> getSurahStatus(int surahNumber) async {
    final all = await getAllStatuses();
    return all[surahNumber] ?? MemorizationStatus.unmemorized;
  }

  /// Updates status of a single Surah and notifies listeners.
  Future<void> setSurahStatus(int surahNumber, MemorizationStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$surahNumber', status.name);

    _cache ??= await getAllStatuses();
    _cache![surahNumber] = status;
    changeNotifier.value++;
    // تحديث حالة الحفظ نشاطُ حفظ يُسجَّل في تقويم الالتزام.
    if (status != MemorizationStatus.unmemorized) {
      await HifzActivityStore.instance.recordActivity(ayahs: 1);
    }
  }

  /// Batch update multiple Surahs (e.g. marking an entire Juz as mastered).
  Future<void> batchSetStatus(Iterable<int> surahNumbers, MemorizationStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    _cache ??= await getAllStatuses();

    for (final num in surahNumbers) {
      await prefs.setString('$_prefix$num', status.name);
      _cache![num] = status;
    }
    changeNotifier.value++;
    if (status != MemorizationStatus.unmemorized) {
      await HifzActivityStore.instance.recordActivity(ayahs: 1);
    }
  }

  /// Calculates statistical metrics for Module 1.
  Map<String, dynamic> calculateStats(Map<int, MemorizationStatus> statuses) {
    int mastered = 0;
    int reviewing = 0;
    int unmemorized = 0;

    for (int i = 1; i <= 114; i++) {
      final st = statuses[i] ?? MemorizationStatus.unmemorized;
      if (st == MemorizationStatus.mastered) {
        mastered++;
      } else if (st == MemorizationStatus.reviewing) {
        reviewing++;
      } else {
        unmemorized++;
      }
    }

    final double percent = (mastered / 114.0) * 100.0;

    return {
      'mastered': mastered,
      'reviewing': reviewing,
      'unmemorized': unmemorized,
      'percent': percent,
    };
  }
}
