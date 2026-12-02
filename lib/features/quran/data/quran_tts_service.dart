import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../domain/quran_models.dart';
import '../domain/quran_text.dart';

/// بديل النطق الآلي (TTS) لتلاوة القرآن عند غياب التسجيل الصوتي.
///
/// متى يُستخدم: عندما لا تكون السورة محمّلة أوفلاين ولا يوجد اتصال
/// بالإنترنت لبثّها. يقرأ الآيات بصوت آلي عربي (محرك TTS في الجهاز)
/// بعد تجريد التشكيل لتحسين النطق.
///
/// هذا نطق آلي وليس تلاوة: لا أحكام تجويد ولا مخارج دقيقة، ويجب
/// توضيح ذلك في الواجهة أينما عُرض. لا يغني عن الاستماع إلى قارئ
/// متقن، ولا عن تحميل التلاوة الصوتية عند توفر الاتصال.
class QuranTtsService {
  QuranTtsService._();
  static final QuranTtsService instance = QuranTtsService._();

  final FlutterTts _tts = FlutterTts();

  List<Ayah>? _queue;
  int _index = 0;
  bool _speaking = false;
  bool _configured = false;
  void Function(int ayahIndex)? _onAyahStarted;
  void Function()? _onDone;

  bool get isSpeaking => _speaking;

  /// يهيّئ محرك TTS بالعربية (ar-SA ثم ar-EG ثم أول صوت عربي).
  /// يعيد false إن لم يتوفر صوت عربي في الجهاز.
  Future<bool> _configure() async {
    if (_configured) return true;
    try {
      final dynamic rawLanguages = await _tts.getLanguages;
      final languages = rawLanguages is List
          ? rawLanguages.map((e) => e.toString()).toList()
          : <String>[];
      final arLocales = languages
          .where((l) => l.replaceAll('_', '-').toLowerCase().startsWith('ar'))
          .toList();
      String? locale;
      if (arLocales.isNotEmpty) {
        locale = arLocales.firstWhere(
          (l) => l.replaceAll('_', '-').toLowerCase() == 'ar-sa',
          orElse: () => arLocales.firstWhere(
            (l) => l.replaceAll('_', '-').toLowerCase() == 'ar-eg',
            orElse: () => arLocales.first,
          ),
        );
      } else {
        // getLanguages قد لا تسرد الأصوات؛ جرّب ar-SA مباشرة.
        try {
          final avail = await _tts.isLanguageAvailable('ar-SA');
          if (avail == true || avail == 1 || avail == 'true') {
            locale = 'ar-SA';
          }
        } catch (_) {}
      }
      if (locale == null) return false;
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.0);
      _tts.setCompletionHandler(_speakNext);
      _configured = true;
      return true;
    } catch (e) {
      debugPrint('QuranTtsService configure failed: $e');
      return false;
    }
  }

  /// ينطق آيات سورة كاملة بالتسلسل. يعيد false إن تعذّر (لا صوت
  /// عربي). [onAyahStarted] يُستدعى مع فهرس الآية عند بدء نطقها.
  Future<bool> speakSurah(
    List<Ayah> ayahs, {
    void Function(int ayahIndex)? onAyahStarted,
    void Function()? onDone,
  }) async {
    if (ayahs.isEmpty) return false;
    await stop();
    if (!await _configure()) return false;
    _queue = List<Ayah>.from(ayahs);
    _index = 0;
    _onAyahStarted = onAyahStarted;
    _onDone = onDone;
    _speaking = true;
    await _speakCurrent();
    return true;
  }

  /// ينطق نص آية واحدة آلياً.
  Future<bool> speakText(String text) async {
    await stop();
    if (!await _configure()) return false;
    _queue = null;
    _speaking = true;
    await _tts.speak(normalizeArabic(text));
    return true;
  }

  Future<void> _speakCurrent() async {
    final queue = _queue;
    if (queue == null || _index >= queue.length) {
      _speaking = false;
      _onDone?.call();
      return;
    }
    _onAyahStarted?.call(_index);
    await _tts.speak(normalizeArabic(queue[_index].text));
  }

  void _speakNext() {
    if (!_speaking) return;
    _index++;
    unawaited(_speakCurrent());
  }

  /// يوقف النطق الآلي فوراً.
  Future<void> stop() async {
    _speaking = false;
    _queue = null;
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
