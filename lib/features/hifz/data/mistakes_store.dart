import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/memorization_models.dart';

/// Lightweight local store for interactive recitation mistakes (Module 2).
class MistakesStore {
  MistakesStore._();
  static final MistakesStore instance = MistakesStore._();

  static const String _key = 'hifz_mistakes_list_v1';

  /// ValueNotifier to trigger real-time updates for mistake badge counts.
  final ValueNotifier<int> countNotifier = ValueNotifier<int>(0);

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
  Future<void> addMistake(HifzMistake mistake) async {
    final list = await getMistakes();

    // Check if word in this exact ayah is already logged
    final existingIndex = list.indexWhere((m) =>
        m.surahId == mistake.surahId &&
        m.ayahNumber == mistake.ayahNumber &&
        m.wordIndex == mistake.wordIndex);

    if (existingIndex >= 0) {
      // Update with latest timestamp
      list[existingIndex] = mistake;
    } else {
      list.insert(0, mistake);
    }

    await _save(list);
  }

  /// Removes a single mistake by its unique ID ("تم الإتقان").
  Future<void> removeMistake(String id) async {
    final list = await getMistakes();
    list.removeWhere((m) => m.id == id);
    await _save(list);
  }

  /// Removes all mistakes for a given Surah.
  Future<void> removeMistakesForSurah(int surahId) async {
    final list = await getMistakes();
    list.removeWhere((m) => m.surahId == surahId);
    await _save(list);
  }

  /// Clears all recorded mistakes.
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    _cache = [];
    countNotifier.value = 0;
  }

  Future<void> _save(List<HifzMistake> list) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = list.map((m) => m.toJson()).toList();
    await prefs.setString(_key, json.encode(jsonList));
    _cache = List<HifzMistake>.from(list);
    countNotifier.value = list.length;
  }
}
