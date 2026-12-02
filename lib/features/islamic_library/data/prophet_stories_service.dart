import 'dart:convert';
import 'package:flutter/services.dart';

import '../domain/prophet_story_models.dart';

class ProphetStoriesService {
  ProphetStoriesService._();
  static final ProphetStoriesService instance = ProphetStoriesService._();

  List<ProphetItem>? _cachedIndex;
  final Map<String, ProphetDetail> _cachedDetails = {};

  /// Loads the index list of all 25 prophets.
  Future<List<ProphetItem>> getProphetsList() async {
    if (_cachedIndex != null) return _cachedIndex!;

    final jsonStr = await rootBundle.loadString('assets/data/prophets/index.json');
    final List<dynamic> list = jsonDecode(jsonStr);
    _cachedIndex = list.map((e) => ProphetItem.fromJson(e as Map<String, dynamic>)).toList();
    _cachedIndex!.sort((a, b) => a.order.compareTo(b.order));
    return _cachedIndex!;
  }

  /// Loads full story chapters for a given prophet id.
  Future<ProphetDetail> getProphetStory(String prophetId) async {
    if (_cachedDetails.containsKey(prophetId)) {
      return _cachedDetails[prophetId]!;
    }

    final jsonStr = await rootBundle.loadString('assets/data/prophets/$prophetId.json');
    final Map<String, dynamic> map = jsonDecode(jsonStr);
    final detail = ProphetDetail.fromJson(map);
    _cachedDetails[prophetId] = detail;
    return detail;
  }

  /// Returns the complete combined Arabic narration text for a given prophet story,
  /// ensuring pure Arabic text suitable for offline Text-to-Speech (TTS).
  Future<String> getFullArabicStoryText(String prophetId, {bool isKids = false}) async {
    final detail = await getProphetStory(prophetId);
    final chapters = isKids ? detail.kidsChapters : detail.adultChapters;
    final buffer = StringBuffer();
    buffer.writeln(detail.prophetName);
    buffer.writeln();
    for (final ch in chapters) {
      if (ch.titleAr.isNotEmpty) {
        buffer.writeln(ch.titleAr);
        buffer.writeln('.');
      }
      if (ch.contentAr.isNotEmpty) {
        buffer.writeln(ch.contentAr);
        buffer.writeln();
      }
    }
    return buffer.toString().trim();
  }
}
