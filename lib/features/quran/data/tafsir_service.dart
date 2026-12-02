import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/storage/hive_boxes.dart';
import '../domain/quran_models.dart';
import '../domain/tafsir_models.dart';

/// Service for loading, caching, and serving Al-Tafsir Al-Muyassar
/// from the local asset JSON (`assets/data/tafsir.json`).
///
/// Implements O(1) in-memory indexing by (surahNumber, numberInSurah),
/// asynchronous preloading, and offline fallback to Hive cache.
class TafsirService {
  TafsirService._();

  static const String assetPath = 'assets/data/tafsir.json';

  static Map<String, String>? _tafsirMap;
  static TafsirData? _tafsirData;
  static bool _isLoading = false;
  static final List<Completer<void>> _pendingWaiters = [];

  /// Returns true if the Tafsir JSON has already been loaded and indexed.
  static bool get isLoaded => _tafsirMap != null && _tafsirMap!.isNotEmpty;

  /// Loads and parses the AlQuran Cloud Tafsir JSON from local assets into memory.
  /// Safe to call concurrently: all concurrent callers share the same loading future.
  static Future<void> loadTafsir() async {
    if (isLoaded) return;

    if (_isLoading) {
      final completer = Completer<void>();
      _pendingWaiters.add(completer);
      return completer.future;
    }

    _isLoading = true;

    try {
      final jsonString = await rootBundle.loadString(assetPath);
      final dynamic rawDecoded = json.decode(jsonString);

      Map<String, dynamic> dataMap;
      if (rawDecoded is Map<String, dynamic>) {
        if (rawDecoded['data'] is Map<String, dynamic>) {
          dataMap = rawDecoded['data'] as Map<String, dynamic>;
        } else {
          dataMap = rawDecoded;
        }
      } else {
        throw const FormatException('Invalid JSON root format in tafsir.json');
      }

      final tafsirData = TafsirData.fromJson(dataMap);
      final cache = <String, String>{};

      for (final surah in tafsirData.surahs) {
        for (final ayah in surah.ayahs) {
          cache['${surah.number}_${ayah.numberInSurah}'] = ayah.text.trim();
        }
      }

      _tafsirData = tafsirData;
      _tafsirMap = cache;
      debugPrint('TafsirService: Successfully loaded ${cache.length} ayahs across ${tafsirData.surahs.length} surahs.');
    } catch (e, stack) {
      debugPrint('TafsirService: Error loading tafsir.json: $e\n$stack');
    } finally {
      _isLoading = false;
      for (final waiter in _pendingWaiters) {
        if (!waiter.isCompleted) {
          waiter.complete();
        }
      }
      _pendingWaiters.clear();
    }
  }

  /// Convenience method to initialize the service at startup.
  static Future<void> init() => loadTafsir();

  /// Retrieves the Tafsir text for a specific [surahNumber] and [numberInSurah].
  /// Matches exact key `${surahNumber}_${numberInSurah}` in O(1) time.
  static Future<String> getTafsirByNumbers(int surahNumber, int numberInSurah) async {
    if (!isLoaded) {
      await loadTafsir();
    }

    final key = '${surahNumber}_$numberInSurah';

    // 1. Direct O(1) lookup in memory
    final cachedText = _tafsirMap?[key];
    if (cachedText != null && cachedText.isNotEmpty) {
      return cachedText;
    }

    // 2. Offline persistent Hive cache check
    try {
      final hiveCached = HiveBoxes.tafsirBox.get(key);
      if (hiveCached != null && hiveCached.toString().trim().isNotEmpty) {
        return hiveCached.toString();
      }
    } catch (_) {}

    return 'تفسير هذه الآية الكريمة غير متوفر حالياً في النسخة المحلية.';
  }

  /// Convenience wrapper accepting domain [Ayah] and [Surah] models.
  static Future<String> getTafsir(Ayah ayah, Surah surah) {
    return getTafsirByNumbers(ayah.surahNumber, ayah.numberInSurah);
  }

  /// Retrieves the full [TafsirSurah] object by its [surahNumber], if loaded.
  static TafsirSurah? getSurahTafsir(int surahNumber) {
    if (_tafsirData == null) return null;
    try {
      return _tafsirData!.surahs.firstWhere((s) => s.number == surahNumber);
    } catch (_) {
      return null;
    }
  }

  /// Clears in-memory data (used in unit testing).
  @visibleForTesting
  static void resetForTesting() {
    _tafsirMap = null;
    _tafsirData = null;
    _isLoading = false;
    _pendingWaiters.clear();
  }
}
