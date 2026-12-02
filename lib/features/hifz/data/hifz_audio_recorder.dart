import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// تسجيل صوتي حقيقي لجلسة تسميع كاملة، بالتوازي مع speech_to_text.
///
/// كيف يعمل: عند بدء جلسة التسميع يُفتح ملف m4a محلي واحد للجلسة
/// (في مجلد miqat_hifz_recordings)، وتُربط الأخطاء المسجلة في تلك
/// الجلسة بمسار الملف عبر [HifzMistake.audioPath]، فيستطيع المستخدم
/// سماع قراءته عند موضع الخطأ من شاشة «أخطائي».
///
/// قيد منصّة موثّق: التسجيل والتعرف الصوتي يتشاركان الميكروفون نفسه.
/// على معظم أجهزة أندرويد يعملان معاً إن بدأ التسجيل قبل التعرف
/// الصوتي، لكن على بعض الأجهزة قد يوقف نظام التعرف التسجيل أو يمنعه
/// (فيعيد stop() قيمة null أو ملفاً فارغاً). عندها يُعامل التسجيل
/// كغير متاح في تلك الجلسة ويستمر التسميع دون تسجيل، ولا يُحفظ
/// مسار صوتي للأخطاء. التسجيل يُحفظ على الجهاز فقط ولا يُرسل إلى
/// أي مكان، ويُحذف الملف عند حذف آخر خطأ يشير إليه.
class HifzAudioRecorder {
  HifzAudioRecorder._();
  static final HifzAudioRecorder instance = HifzAudioRecorder._();

  AudioRecorder? _recorder;
  String? _currentPath;

  /// مسار تسجيل الجلسة الجارية، أو null إن لم يكن التسجيل يعمل.
  String? get currentPath => _currentPath;

  bool get isRecording => _currentPath != null;

  /// يبدأ تسجيل جلسة جديدة. يُستدعى قبل بدء التعرف الصوتي.
  /// يعيد مسار الملف، أو null إن تعذّر التسجيل (ويب/إذن/تعارض ميكروفون).
  Future<String?> startSession({required int surahNumber}) async {
    if (kIsWeb) return null;
    if (_currentPath != null) return _currentPath;
    try {
      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) {
        debugPrint('HifzAudioRecorder: microphone permission denied');
        return null;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/miqat_hifz_recordings');
      if (!await dir.exists()) await dir.create(recursive: true);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final path = '${dir.path}/tasmee_s${surahNumber}_$stamp.m4a';
      await _recorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
      _currentPath = path;
      return path;
    } catch (e) {
      // تعارض ميكروفون أو أي عطل: التسميع يستمر دون تسجيل.
      debugPrint('HifzAudioRecorder start failed: $e');
      _currentPath = null;
      return null;
    }
  }

  /// يوقف تسجيل الجلسة ويعيد مسار الملف، أو null إن لم يكن هناك
  /// تسجيل صالح (ملف مفقود أو فارغ يُعامل كتسجيل غير متاح).
  Future<String?> stopSession() async {
    final path = _currentPath;
    _currentPath = null;
    if (_recorder == null || path == null) return null;
    try {
      final stoppedPath = await _recorder!.stop();
      final filePath = stoppedPath ?? path;
      final file = File(filePath);
      if (!await file.exists() || await file.length() == 0) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
        return null;
      }
      return filePath;
    } catch (e) {
      debugPrint('HifzAudioRecorder stop failed: $e');
      return null;
    }
  }

  /// يلغي تسجيل الجلسة الجارية ويحذف ملفه الجزئي.
  Future<void> cancelSession() async {
    _currentPath = null;
    try {
      await _recorder?.cancel();
    } catch (_) {}
  }

  /// يحذف ملف تسجيل إن لم تعد أي أخطاء تشير إليه.
  /// تُستدعى عند حذف خطأ أو مسح السجل، مع قائمة المسارات التي ما
  /// زالت مستخدمة من الأخطاء الباقية.
  static Future<void> deleteIfUnreferenced(
    String path,
    Iterable<String> referencedPaths,
  ) async {
    if (kIsWeb || path.isEmpty || referencedPaths.contains(path)) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
