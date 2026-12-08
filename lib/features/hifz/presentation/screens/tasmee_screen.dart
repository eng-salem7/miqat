import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/features/hifz/data/arabic_speech_pack_service.dart';
import 'package:miqat/features/hifz/data/tasmee_speech_settings.dart';
import 'package:miqat/features/hifz/data/hifz_audio_recorder.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'package:miqat/services/misbar_recitation_service.dart';

/// شاشة التسميع بأسلوب مسبار: سورة أو جزء أو نطاق آيات.
///
/// يختار المستخدم النطاق، ثم يسمّع بالصوت فتظهر الآيات كلمة كلمة مع
/// قراءته، ويُنبَّه على الخطأ في موضعه (مبدّلة/متخطاة) مع ملاحظة
/// تجويد آلية. عند تعذّر التعرف الصوتي يتحول تلقائياً إلى «نمط
/// مسبار» (اختيار الكلمة التالية من 4 خيارات) أو الكشف اليدوي.
///
/// قيد معروف: التعرف الصوتي يعتمد على جهاز المستخدم (speech_to_text)
/// وقد يخطئ في سماع كلمة صحيحة؛ وملاحظات التجويد آلية وقد تخطئ.
/// لا تغني عن القراءة على معلّم متقن.
///
/// قيد الحزمة العربية: التسميع الصوتي دون إنترنت يتطلب حزمة التعرف
/// الصوتي العربية مثبّتة على الجهاز. الوضع الافتراضي «تلقائي»:
/// يجرّب دون إنترنت أولاً، وإن لم تكن الحزمة مثبّتة ينتقل أونلاين
/// عند وجود إنترنت — فلا يمنع غياب الحزمة التسميع أونلاين أبداً.
/// بوابة تنزيل الحزمة الملزمة تظهر فقط في وضع «دون إنترنت فقط»،
/// أو في الوضع التلقائي عندما لا توجد حزمة ولا إنترنت معاً.
/// أندرويد لا يسمح لتطبيق خارجي بتنزيل الحزمة بنفسه، فالتطبيق
/// يفتح صفحة التنزيل الرسمية في إعدادات النظام؛ التنزيل يحتاج
/// إنترنت مرة واحدة فقط، وبعدها يعمل التسميع دون إنترنت تماماً.
/// البديل دون صوت هو «نمط مسبار».
class TasmeeScreen extends ConsumerStatefulWidget {
  const TasmeeScreen({
    super.key,
    this.surahNumber = 1,
    this.fromAyah,
    this.toAyah,
    this.juzNumber,
  });

  /// السورة الافتراضية (1 = الفاتحة).
  final int surahNumber;

  /// نطاق الآيات داخل السورة (شامل)، أو null لكامل السورة.
  final int? fromAyah;
  final int? toAyah;

  /// الجزء الافتراضي إن حُدد (يقدَّم على السورة).
  final int? juzNumber;

  @override
  ConsumerState<TasmeeScreen> createState() => _TasmeeScreenState();
}

enum _TasmeeScope { surah, juz }

class _TasmeeScreenState extends ConsumerState<TasmeeScreen> {
  late _TasmeeScope _scope;
  late int _selectedSurah;
  late int _selectedJuz;
  int _fromAyah = 1;
  int _toAyah = 7;

  bool _sessionActive = false;
  bool _finished = false;

  List<Ayah> _ayahs = [];
  List<RecitationToken> _tokens = [];
  int _currentIndex = 0;

  /// مؤشرات الكلمات التي كُشفت يدوياً (تلميح/كشف) لا بالنطق الصحيح.
  final Set<int> _manualRevealed = {};
  final Set<int> _mistakeIndices = {};
  int? _hintedIndex;

  int _correctCount = 0;
  int _skippedCount = 0;
  int _substitutedCount = 0;
  final List<RecitationWordResult> _sessionMistakes = [];

  String? _activeAlert;
  String? _activeTajweedNote;
  Timer? _alertTimer;

  // التعرف الصوتي المستمر.
  late final stt.SpeechToText _speech;
  bool _isSpeechAvailable = false;
  bool _isSpeechListening = false;
  bool _speechInitializing = false;
  bool _isStartingListening = false;
  bool _continuousVoiceActive = false;
  Timer? _speechRestartTimer;
  String _lastChunk = '';

  /// هل تبدأ الجلسة الحالية بأول آية في سورة لها بسملة؟
  /// تُحفظ عند بدء الجلسة: البسملة تُقال عند بداية السورة لكنها
  /// ليست من الآية 1، فتُحذف كلماتها البادئة من الكلام المسموع
  /// قبل المطابقة (انظر [_processSpeechChunk]) ولا تُحسب خطأً.
  bool _sessionStartsWithBasmala = false;

  /// عدّاد أخطاء التعرف الصوتي المتتالية دون نتيجة ناجحة.
  /// عند 3 أخطاء يتوقف الصوت ويتحول تلقائياً إلى «نمط مسبار»
  /// بدل إعادة تشغيل الاستماع بلا حد. يُصفَّر عند كل نتيجة
  /// ناجحة وعند بدء كل جلسة.
  int _speechErrorCount = 0;

  // نمط مسبار الاحتياطي (اختيار الكلمة التالية) عند غياب الصوت.
  bool _useMisbarFallback = false;
  MisbarQuestion? _misbarQuestion;
  int? _selectedMisbarOptionIndex;

  /// هل وجدنا لغة عربية في التعرف الصوتي على الجهاز؟ null = لم نفحص
  /// بعد. غياب العربية هنا يعني أن حزمة العربية دون نت غير مثبّتة
  /// على الجهاز، فيُلزم التطبيق المستخدم بتنزيلها أولاً (شاشة
  /// التنزيل) قبل أي جلسة تسميع صوتي.
  bool? _onDeviceArabicAvailable;

  /// حالة حزمة العربية (بطاقة الإعدادات + شاشة التنزيل الإلزامية).
  ArabicPackStatus _arabicPackStatus = ArabicPackStatus.unknown;
  bool _packStatusChecking = false;

  /// وضع التعرف الصوتي الذي اختاره المستخدم (تلقائي افتراضياً،
  /// محفوظ في SharedPreferences — انظر TasmeeSpeechSettings).
  TasmeeSpeechMode _speechMode = TasmeeSpeechMode.auto;

  /// هل يعمل الاستماع الحالي دون نت (true) أم أونلاين (false)؟
  /// null قبل أول استماع في الجلسة.
  bool? _listeningOnDevice;

  /// آخر رسالة خطأ تعرف صوتي تُعرض للمستخدم داخل الجلسة، بدل
  /// الصمت السابق (كان الخطأ يُكتب في debugPrint فقط).
  String? _speechErrorMessage;

  /// نص حي (جزئي) لما يسمعه الجهاز الآن — للعرض فقط، لا يُحاذى
  /// مع النص (المحاذاة على النتيجة النهائية فقط).
  String _liveTranscript = '';

  /// هل أُوقف تسجيل الجلسة لإصلاح تعارض الميكروفون؟ مرة واحدة
  /// لكل جلسة: التسجيل والتعرف يتشاركان الميكروفون، وعلى أجهزة
  /// كثيرة يحجز التسجيل الميكروفون فيمنع التعرف أوفلاين وأونلاين
  /// معاً.
  bool _recorderStoppedForSpeech = false;

  /// هل جرّبنا الرجوع الأونلاين بعد فشل دون نت في الوضع التلقائي؟
  /// مرة واحدة لكل جلسة.
  bool _onlineFallbackTried = false;

  /// true عندما تعرض الشاشة بوابة تنزيل الحزمة بدل إعدادات التسميع
  /// (الحزمة غير مثبّتة والمستخدم ضغط «ابدأ التسميع»).
  bool _showPackGate = false;

  /// تنبيه «كلمة غير مؤكدة» عند انخفاض ثقة التعرف الصوتي: لا يُسجَّل
  /// الخطأ نهائياً قبل إعادة قراءة الكلمة.
  String? _uncertainBanner;

  /// مسار تسجيل الجلسة الصوتي (m4a محلي)، أو null إن تعذّر التسجيل
  /// في هذه الجلسة (تعارض ميكروفون أو إذن). تُربط به الأخطاء
  /// المسجلة أثناء الجلسة لسماعها لاحقاً من «أخطائي».
  String? _sessionAudioPath;
  bool _audioRecordingActive = false;

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();
    _scope =
        widget.juzNumber != null ? _TasmeeScope.juz : _TasmeeScope.surah;
    _selectedSurah = widget.surahNumber.clamp(1, 114);
    _selectedJuz = widget.juzNumber?.clamp(1, 30) ?? 1;
    _fromAyah = widget.fromAyah ?? 1;
    _toAyah = widget.toAyah ?? 7;
    // افحص حالة الحزمة العربية فور فتح الشاشة، لتظهر بطاقة
    // «تنزيل الحزمة العربية» بحالتها الصحيحة قبل أن يضغط المستخدم
    // «ابدأ التسميع»، واقرأ وضع التعرف المحفوظ.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPackStatus();
      _loadSpeechMode();
    });
  }

  /// يقرأ وضع التعرف الصوتي المحفوظ (تلقائي إن لم يُحفظ شيء).
  Future<void> _loadSpeechMode() async {
    final mode = await TasmeeSpeechSettings.loadMode();
    if (mounted) setState(() => _speechMode = mode);
  }

  /// يحفظ وضع التعرف الذي اختاره المستخدم من إعدادات التسميع.
  Future<void> _changeSpeechMode(TasmeeSpeechMode mode) async {
    await TasmeeSpeechSettings.saveMode(mode);
    if (mounted) setState(() => _speechMode = mode);
  }

  @override
  void dispose() {
    _alertTimer?.cancel();
    _speechRestartTimer?.cancel();
    _speech.stop();
    // أوقف تسجيل الجلسة إن كان ما زال يعمل عند مغادرة الشاشة.
    unawaited(HifzAudioRecorder.instance.stopSession());
    super.dispose();
  }

  // ---------- بناء النطاق وبدء الجلسة ----------

  List<Ayah> _buildAyahs(QuranData data) {
    if (_scope == _TasmeeScope.juz) {
      return List<Ayah>.from(data.juzs[_selectedJuz] ?? const <Ayah>[]);
    }
    final surah = data.surah(_selectedSurah);
    final from = _fromAyah.clamp(1, surah.ayahs.length);
    final to = _toAyah.clamp(from, surah.ayahs.length);
    return surah.ayahs.sublist(from - 1, to);
  }

  /// يبدأ جلسة تسميع. الحزمة العربية ليست شرطاً لبدء الجلسة إلا
  /// في وضع «دون إنترنت فقط» (أو بلا حزمة ولا إنترنت معاً في
  /// الوضع التلقائي) — انظر [_ensureVoiceReady]. في الوضع
  /// التلقائي والأونلاين يبدأ التسميع الصوتي دون الحزمة، أونلاين
  /// عند وجود إنترنت. البديل دون صوت هو نمط مسبار
  /// ([forceMisbar] = true) الذي يعمل باللمس دون صوت.
  Future<void> _startSession(
    QuranData data, {
    bool forceMisbar = false,
  }) async {
    if (!forceMisbar) {
      final ready = await _ensureVoiceReady();
      if (!ready) {
        // البوابة معروضة: لا نبدأ شيئاً حتى يختار المستخدم.
        if (_showPackGate) return;
        // فشل التهيئة أو لا إنترنت في وضع أونلاين فقط: ابدأ
        // الجلسة بنمط مسبار بدل التوقف صامتاً (السبب عُرض
        // للمستخدم داخل _ensureVoiceReady).
        if (mounted) return _startSession(data, forceMisbar: true);
        return;
      }
    }
    final ayahs = _buildAyahs(data);
    if (ayahs.isEmpty) return;
    _sessionStartsWithBasmala = ayahs.first.numberInSurah == 1 &&
        data.surah(ayahs.first.surahNumber).basmala != null;
    final tokens = RecitationEngine.buildTokens(ayahs);
    setState(() {
      _ayahs = ayahs;
      _tokens = tokens;
      _currentIndex = 0;
      _manualRevealed.clear();
      _mistakeIndices.clear();
      _hintedIndex = null;
      _correctCount = 0;
      _skippedCount = 0;
      _substitutedCount = 0;
      _sessionMistakes.clear();
      _activeAlert = null;
      _activeTajweedNote = null;
      _sessionActive = true;
      _finished = false;
      _useMisbarFallback = false;
      _misbarQuestion = null;
      _selectedMisbarOptionIndex = null;
      _lastChunk = '';
      _speechErrorCount = 0;
      _speechErrorMessage = null;
      _liveTranscript = '';
      _listeningOnDevice = null;
      _recorderStoppedForSpeech = false;
      _onlineFallbackTried = false;
      _sessionAudioPath = null;
      _audioRecordingActive = false;
    });
    if (forceMisbar) {
      // بديل الحزمة الوحيد: نمط مسبار باللمس، دون أي تسجيل صوتي.
      // الميكروفون حر هنا، فيعمل تسجيل الجلسة دون تعارض.
      if (mounted) {
        setState(() => _useMisbarFallback = true);
        _loadNextMisbarQuestion();
      }
      await _startSessionRecorderIfPossible();
      return;
    }
    await _startVoice();
    // تسجيل الجلسة الصوتي يبدأ بعد نجاح الاستماع — لا قبله أبداً:
    // بدؤه أولاً كان يحجز الميكروفون فيمنع التعرف الصوتي على
    // أجهزة كثيرة، فيظهر التسميع معطلاً أوفلاين وأونلاين معاً.
    // وإن أوقف خطأُ تعرفٍ التسجيلَ يُعاد الاستماع دونه (انظر
    // _onSpeechError).
    await _startSessionRecorderIfPossible();
  }

  /// يبدأ تسجيل الجلسة الصوتي (m4a محلي) إن أمكن، دون إيقاف
  /// التسميع عند فشله. يعيد مسار الملف أو null.
  Future<void> _startSessionRecorderIfPossible() async {
    if (!mounted || _finished) return;
    final audioPath = await HifzAudioRecorder.instance
        .startSession(surahNumber: _selectedSurah);
    if (mounted) {
      setState(() {
        _sessionAudioPath = audioPath;
        _audioRecordingActive = audioPath != null;
      });
    }
  }

  /// يجهّز التعرف الصوتي قبل بدء جلسة صوتية. يعيد true إن كان
  /// بالإمكان بدء الاستماع (دون نت أو أونلاين حسب الوضع)، وfalse
  /// بعد عرض السبب للمستخدم: بوابة الحزمة في وضع «دون إنترنت
  /// فقط» أو بلا حزمة ولا إنترنت، أو رسالة فشل التهيئة، أو رسالة
  /// انعدام الإنترنت في وضع «أونلاين فقط».
  Future<bool> _ensureVoiceReady() async {
    // 1) التهيئة أولاً (مع إعادة محاولة واحدة) — لا جلسة صوتية
    // قبل نجاحها، ولا صمت عند فشلها.
    if (!_isSpeechAvailable) {
      final ok = await _initSpeechRecognizer();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_speechErrorMessage ??
                  'تعذّرت تهيئة التعرف الصوتي على هذا الجهاز — سيبدأ التسميع بنمط مسبار.'),
              backgroundColor: const Color(0xFFD32F2F),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 5),
            ),
          );
        }
        return false;
      }
    }
    // 2) فحص الحزمة العربية (للعرض ولاتخاذ القرار، لا للمنع).
    final hasArabic = await _checkOnDeviceArabic();
    // 3) وضع «دون إنترنت فقط»: الحزمة شرط — البوابة الملزمة هنا فقط.
    if (_speechMode == TasmeeSpeechMode.offlineOnly && !hasArabic) {
      if (mounted) setState(() => _showPackGate = true);
      return false;
    }
    // 4) الوضع التلقائي بلا حزمة ولا إنترنت: البوابة أيضاً، لأن
    // الصوت لن يعمل بأي وضع.
    if (_speechMode == TasmeeSpeechMode.auto && !hasArabic) {
      final online = await TasmeeSpeechSettings.hasInternet();
      if (!online) {
        if (mounted) setState(() => _showPackGate = true);
        return false;
      }
    }
    // 5) وضع «أونلاين فقط» بلا إنترنت: رسالة واضحة، لا بوابة حزمة.
    if (_speechMode == TasmeeSpeechMode.onlineOnly) {
      final online = await TasmeeSpeechSettings.hasInternet();
      if (!online) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'وضع التسميع «أونلاين فقط» يحتاج إنترنت — تحقق من الاتصال أو بدّل الوضع إلى «تلقائي».'),
              backgroundColor: Color(0xFFD32F2F),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 5),
            ),
          );
        }
        return false;
      }
    }
    return true;
  }

  Future<void> _stopSession() async {
    _continuousVoiceActive = false;
    _speechRestartTimer?.cancel();
    await _speech.stop();
    final audioPath = await HifzAudioRecorder.instance.stopSession();
    if (mounted) {
      setState(() {
        _isSpeechListening = false;
        _sessionActive = false;
        _audioRecordingActive = false;
        if (audioPath != null) _sessionAudioPath = audioPath;
      });
    }
  }

  void _finishSession() {
    _continuousVoiceActive = false;
    _speechRestartTimer?.cancel();
    unawaited(_speech.stop());
    unawaited(HifzAudioRecorder.instance.stopSession().then((path) {
      if (mounted && path != null) {
        setState(() {
          _sessionAudioPath = path;
          _audioRecordingActive = false;
        });
      } else if (mounted) {
        setState(() => _audioRecordingActive = false);
      }
    }));
    if (mounted) {
      setState(() {
        _finished = true;
        _isSpeechListening = false;
      });
    }
  }

  // ---------- التعرف الصوتي المستمر ----------

  /// يهيّئ التعرف الصوتي قبل أي استماع، مع إعادة محاولة واحدة.
  /// يعيد true عند النجاح، وfalse مع رسالة عربية واضحة في
  /// [_speechErrorMessage] عند الفشل — بدل الصمت السابق (كان
  /// الفشل يُكتب في debugPrint فقط فيتحول التسميع إلى مسبار دون
  /// أن يعرف المستخدم لماذا).
  Future<bool> _initSpeechRecognizer() async {
    if (_isSpeechAvailable) return true;
    if (_speechInitializing) {
      // انتظر التهيئة الجارية بدل تهيئة ثانية متزامنة.
      var waited = 0;
      while (_speechInitializing && waited < 30) {
        await Future.delayed(const Duration(milliseconds: 100));
        waited++;
      }
      return _isSpeechAvailable;
    }
    _speechInitializing = true;
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          // بمهلة: مكالمة المنصة بلا مهلة تعلّق إلى الأبد إن لم
          // تردّ خدمة التعرف على الجهاز (كما حدث في صفحة القرآن).
          final available = await TasmeeSpeechSettings.withTimeout<bool>(
            _speech.initialize(
              onStatus: _onSpeechStatus,
              onError: _onSpeechError,
              debugLogging: false,
            ),
            TasmeeSpeechSettings.initTimeout,
            () => false,
          );
          if (available) {
            if (mounted) {
              setState(() {
                _isSpeechAvailable = true;
                          _speechErrorMessage = null;
              });
            }
            return true;
          }
        } catch (e) {
          debugPrint('Tasmee speech init error (attempt $attempt): $e');
        }
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      if (mounted) {
        setState(() {
          _isSpeechAvailable = false;
          _speechErrorMessage =
              'تعذّرت تهيئة التعرف الصوتي على هذا الجهاز — تأكد من وجود خدمة التعرف الصوتي (Google) ومنح إذن الميكروفون، ثم أعد المحاولة.';
        });
      }
      return false;
    } finally {
      _speechInitializing = false;
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'listening') {
      if (!_isSpeechListening) setState(() => _isSpeechListening = true);
    } else if (status == 'notListening' || status == 'done') {
      if (_isSpeechListening) setState(() => _isSpeechListening = false);
      if (_continuousVoiceActive && _sessionActive && !_finished) {
        _scheduleSpeechRestart();
      }
    }
  }

  void _onSpeechError(dynamic error) {
    if (!mounted) return;
    final code = TasmeeSpeechSettings.errorCode(error);
    final message = TasmeeSpeechSettings.describeError(error);
    // أخطاء الصمت المؤقتة (لم يُسمع شيء): أعد الاستماع فقط،
    // ولا تُحتسب نحو التحويل إلى مسبار ولا تُزعج المستخدم.
    if (TasmeeSpeechSettings.isIgnorableError(code)) {
      if (_continuousVoiceActive && _sessionActive && !_finished) {
        _scheduleSpeechRestart();
      }
      return;
    }
    // تعارض الميكروفون مع تسجيل الجلسة: أوقف التسجيل وأعد
    // الاستماع مرة واحدة دونه (مرة واحدة لكل جلسة).
    if (_audioRecordingActive && !_recorderStoppedForSpeech) {
      _recorderStoppedForSpeech = true;
      unawaited(HifzAudioRecorder.instance.stopSession().then((_) {
        if (mounted) {
          setState(() => _audioRecordingActive = false);
        }
      }));
      _speechErrorCount = 0;
      if (mounted) {
        setState(() {
          _speechErrorMessage =
              'تعارض الميكروفون مع تسجيل الجلسة — أُوقف التسجيل وسيُعاد التسميع الصوتي.';
        });
      }
      _scheduleSpeechRestart();
      return;
    }
    // الوضع التلقائي: فشل دون نت → جرّب الأونلاين مرة واحدة.
    if (_speechMode == TasmeeSpeechMode.auto &&
        _listeningOnDevice == true &&
        !_onlineFallbackTried &&
        TasmeeSpeechSettings.isOfflineFailure(code)) {
      _onlineFallbackTried = true;
      if (mounted) {
        setState(() {
          _speechErrorMessage =
              'التعرف دون إنترنت غير متاح على هذا الجهاز — سأحاول أونلاين.';
        });
      }
      _scheduleSpeechRestart();
      return;
    }
    // أخطاء حقيقية أخرى: اعرض السبب الحقيقي، وعدّها نحو مسبار.
    if (mounted) setState(() => _speechErrorMessage = message);
    if (_continuousVoiceActive && _sessionActive && !_finished) {
      _speechErrorCount++;
      if (_speechErrorCount >= 3) {
        // ثلاث أخطاء متتالية دون نتيجة ناجحة: أوقف الصوت وحوّل
        // تلقائياً إلى «نمط مسبار» بدل إعادة تشغيل الاستماع بلا حد.
        _continuousVoiceActive = false;
        _speechRestartTimer?.cancel();
        unawaited(_speech.stop());
        _speechErrorCount = 0;
        setState(() {
          _isSpeechListening = false;
          _useMisbarFallback = true;
        });
        _loadNextMisbarQuestion();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$message تم التحويل تلقائياً إلى «نمط مسبار» أوفلاين.'),
            backgroundColor: const Color(0xFF156575),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
        return;
      }
      _scheduleSpeechRestart();
    } else if (_isSpeechListening) {
      setState(() => _isSpeechListening = false);
    }
  }

  void _scheduleSpeechRestart({
    Duration delay = const Duration(milliseconds: 300),
  }) {
    if (!_continuousVoiceActive || !_sessionActive || _finished || !mounted) {
      return;
    }
    _speechRestartTimer?.cancel();
    _speechRestartTimer = Timer(delay, () {
      if (_continuousVoiceActive && _sessionActive && mounted && !_finished) {
        if (!_speech.isListening && !_isStartingListening) {
          _startListeningSession();
        }
      }
    });
  }

  /// يفحص إن كانت العربية متوفرة في التعرف الصوتي على الجهاز
  /// (on-device). غيابها يعني أن حزمة اللغة العربية دون نت غير
  /// مثبّتة على الجهاز — لكنها ليست شرطاً للاستماع في الوضع
  /// التلقائي أو الأونلاين، بل تُستخدم لاختيار الوضع فقط.
  ///
  /// قيد: مكتبة speech_to_text لا تكشف مباشرة عن وجود حزمة اللغة
  /// دون نت؛ وجود لغة عربية في locales() أفضل إشارة متاحة.
  Future<bool> _checkOnDeviceArabic() async {
    if (!_isSpeechAvailable) {
      await _initSpeechRecognizer();
      if (!_isSpeechAvailable) return false;
    }
    try {
      // بمهلة مثل التهيئة: locales() بلا مهلة تعلّق فحص الحزمة.
      final locales =
          await TasmeeSpeechSettings.withTimeout<List<stt.LocaleName>>(
        _speech.locales(),
        TasmeeSpeechSettings.localesTimeout,
        () => const <stt.LocaleName>[],
      );
      final hasArabic =
          locales.any((l) => l.localeId.startsWith('ar'));
      if (mounted) {
        setState(() {
          _onDeviceArabicAvailable = hasArabic;
          _arabicPackStatus =
              ArabicSpeechPackService.instance.statusFrom(
            speechAvailable: true,
            hasArabic: hasArabic,
          );
        });
      }
      return hasArabic;
    } catch (_) {
      return false;
    }
  }

  /// يحدّث حالة حزمة العربية لعرضها في بطاقة الإعدادات. يُستدعى
  /// عند فتح الشاشة، وعند العودة من صفحة التنزيل عبر «أعد الفحص».
  /// يعيد true إن كانت الحزمة مثبّتة.
  Future<bool> _refreshPackStatus() async {
    if (_packStatusChecking) return _arabicPackStatus ==
        ArabicPackStatus.installed;
    _packStatusChecking = true;
    if (mounted) {
      setState(() => _arabicPackStatus = ArabicPackStatus.checking);
    }
    try {
      if (!_isSpeechAvailable) {
        await _initSpeechRecognizer();
      }
      if (!_isSpeechAvailable) {
        if (mounted) {
          setState(
              () => _arabicPackStatus = ArabicPackStatus.unsupported);
        }
        return false;
      }
      final hasArabic = await _checkOnDeviceArabic();
      return hasArabic;
    } finally {
      _packStatusChecking = false;
    }
  }

  /// يفتح صفحة تنزيل الحزمة العربية الرسمية في إعدادات النظام
  /// (عبر ArabicSpeechPackService). إن تعذّر فتحها يُعرض المسار
  /// اليدوي للمستخدم.
  Future<void> _openPackDownload() async {
    final opened = await ArabicSpeechPackService.instance
        .openDownloadSettings();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذّر فتح صفحة التنزيل تلقائياً — افتحها يدوياً: '
            '${ArabicSpeechPackService.manualSettingsPath}',
          ),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _startVoice() async {
    final micStatus = await Permission.microphone.request();
    if (micStatus.isDenied ||
        micStatus.isPermanentlyDenied ||
        micStatus.isRestricted) {
      if (!mounted) return;
      setState(() => _useMisbarFallback = true);
      _loadNextMisbarQuestion();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
              'يرجى منح إذن الميكروفون للتسميع الصوتي، أو استخدم «نمط مسبار» باللمس.'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'الإعدادات',
            textColor: Colors.white,
            onPressed: openAppSettings,
          ),
        ),
      );
      return;
    }

    // (أُزيل فحص الحزمة الملزم من هنا: الوضع التلقائي والأونلاين
    // يعملان دون الحزمة، والبوابة تظهر فقط عند بدء الجلسة وفي
    // وضع «دون إنترنت فقط» أو بلا حزمة ولا إنترنت — انظر
    // _ensureVoiceReady. الفحص السابق كان يحوّل إلى مسبار بصمت
    // كلما غابت الحزمة، حتى مع وجود إنترنت.)
    _continuousVoiceActive = true;
    _speechErrorCount = 0;
    await _startListeningSession();
  }

  Future<void> _startListeningSession() async {
    if (!_continuousVoiceActive || !mounted || !_sessionActive || _finished) {
      return;
    }
    if (_isStartingListening || _speech.isListening) return;
    _isStartingListening = true;

    if (!_isSpeechAvailable) {
      await _initSpeechRecognizer();
      if (!_isSpeechAvailable) {
        _continuousVoiceActive = false;
        _isStartingListening = false;
        if (mounted) {
          setState(() {
            _isSpeechListening = false;
            _useMisbarFallback = true;
          });
          _loadNextMisbarQuestion();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'التعرف الصوتي غير متوفر على هذا الجهاز. تم التحويل إلى «نمط مسبار» أوفلاين.'),
              backgroundColor: Color(0xFF156575),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 4),
            ),
          );
        }
        return;
      }
    }

    try {
      // اللغة: عربية فعلاً من المتاح على الجهاز (ar_SA أولاً، ثم
      // أي عربية). إن لم توجد عربية أصلاً فلا نبدأ استماعاً سيفشل،
      // بل نُخبر المستخدم ونحوّل إلى مسبار.
      String? localeToUse;
      try {
        // بمهلة مثل التهيئة: locales() بلا مهلة تعلّق بدء الجلسة.
        final locales =
            await TasmeeSpeechSettings.withTimeout<List<stt.LocaleName>>(
          _speech.locales(),
          TasmeeSpeechSettings.localesTimeout,
          () => const <stt.LocaleName>[],
        );
        localeToUse = TasmeeSpeechSettings.pickArabicLocale(locales);
      } catch (_) {}
      if (localeToUse == null) {
        _continuousVoiceActive = false;
        _isStartingListening = false;
        if (mounted) {
          setState(() {
            _isSpeechListening = false;
            _useMisbarFallback = true;
            _speechErrorMessage =
                'لا توجد لغة عربية في التعرف الصوتي على هذا الجهاز — أضف العربية من إعدادات النظام أو استخدم «نمط مسبار».';
          });
          _loadNextMisbarQuestion();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'لا توجد لغة عربية في التعرف الصوتي على هذا الجهاز. تم التحويل إلى «نمط مسبار».'),
              backgroundColor: Color(0xFF156575),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 4),
            ),
          );
        }
        return;
      }

      // الوضع: تلقائي (دون نت إن كانت الحزمة مثبّتة، وإلا أونلاين)،
      // أو كما اختار المستخدم صراحة. كان onDevice: true دائماً،
      // فيفشل الاستماع أوفلاين وأونلاين معاً عند غياب الحزمة.
      if (_onDeviceArabicAvailable == null) {
        await _checkOnDeviceArabic();
      }
      final online = await TasmeeSpeechSettings.hasInternet();
      var onDevice = TasmeeSpeechSettings.resolveOnDevice(
        mode: _speechMode,
        offlinePackAvailable: _onDeviceArabicAvailable ?? false,
        onlineAvailable: online,
      );
      if (_onlineFallbackTried) onDevice = false;
      _listeningOnDevice = onDevice;

      // بدء الاستماع بمهلة: مكالمة المنصة بلا مهلة تعلّق الزر
      // على «جارٍ البدء» إلى الأبد إن لم تردّ الخدمة.
      //
      // إصلاح جذري (ديسمبر 2026): `SpeechToText.listen()` في
      // speech_to_text 7.x يعيد Future يُكمل بـ null دائماً،
      // فكان `listenResult == true` خطأً أبداً. الإشارة الصحيحة
      // الوحيدة هي وصول حالة `listening`.
      SpeechStartFailure? listenFailure;
      var started = false;
      var listenTimedOut = false;
      try {
        await TasmeeSpeechSettings.withTimeout<dynamic>(
          _speech.listen(
            onResult: (result) {
              if (!mounted || !_continuousVoiceActive || _finished) return;
              // نتيجة ناجحة: صفّر عدّاد الأخطاء المتتالية.
              if (result.recognizedWords.isNotEmpty) {
                _speechErrorCount = 0;
              }
              // ثقة أفضل بديل تعرف صوتي، إن أبلغت المنصة عنها.
              // speech_to_text 7: result.alternates[].confidence (0..1).
              double? confidence;
              try {
                if (result.alternates.isNotEmpty) {
                  confidence = result.alternates.first.confidence;
                }
              } catch (_) {
                confidence = null;
              }
              _processSpeechChunk(
                result.recognizedWords,
                confidence: confidence,
                isFinal: result.finalResult,
              );
            },
            listenOptions: stt.SpeechListenOptions(
              listenFor: const Duration(hours: 1),
              pauseFor: const Duration(seconds: 12),
              localeId: localeToUse,
              listenMode: stt.ListenMode.confirmation,
              cancelOnError: false,
              partialResults: true,
              autoPunctuation: false,
              onDevice: onDevice,
            ),
          ),
          TasmeeSpeechSettings.listenStartTimeout,
          () {
            listenTimedOut = true;
            return false;
          },
        );
        if (listenTimedOut) {
          listenFailure = SpeechStartFailure.listenTimeout;
        } else {
          // listen() عاد دون رمي: لا يعني أن الاستماع بدأ —
          // المنصة قد ترفض بصمت (بلا حزمة دون نت مثلاً). انتظر
          // حالة `listening` الفعلية بمهلة قصيرة.
          started = await TasmeeSpeechSettings.waitForListening(
            isListening: () => _speech.isListening,
            timeout: const Duration(seconds: 5),
          );
          if (!started) {
            listenFailure = SpeechStartFailure.listenRejected;
          }
        }
      } catch (e) {
        debugPrint('Tasmee listen error: $e');
        listenFailure = TasmeeSpeechSettings.classifyListenFailure(
          timedOut: false,
          threw: true,
          errorCode: TasmeeSpeechSettings.errorCode(e),
        );
      }
      if (!started) {
        // بدء متأخر محتمل بعد المهلة: ألغِه كي لا يعمل
        // الميكروفون في الخلفية دون أن يعرف المستخدم.
        unawaited(_speech.cancel());
        // الوضع التلقائي: فشل بدء الاستماع دون نت → جرّب
        // الأونلاين مرة واحدة قبل التحويل إلى مسبار.
        // قبل إعادة المحاولة: صفّر عدّاد الأخطاء، وأمهل
        // المعرّف 800ms ليتحرر بعد الإلغاء.
        if (_speechMode == TasmeeSpeechMode.auto &&
            _listeningOnDevice == true &&
            !_onlineFallbackTried) {
          _onlineFallbackTried = true;
          _speechErrorCount = 0;
          if (mounted) {
            setState(() {
              _speechErrorMessage =
                  'تعذّر بدء التعرف دون إنترنت — سأحاول أونلاين.';
            });
          }
          _scheduleSpeechRestart(delay: const Duration(milliseconds: 800));
          return;
        }
        _continuousVoiceActive = false;
        if (mounted) {
          setState(() {
            _isSpeechListening = false;
            _useMisbarFallback = true;
            _speechErrorMessage =
                TasmeeSpeechSettings.describeStartFailure(
              listenFailure ?? SpeechStartFailure.listenRejected,
            );
          });
          _loadNextMisbarQuestion();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  '${TasmeeSpeechSettings.describeStartFailure(listenFailure ?? SpeechStartFailure.listenRejected)} تم التحويل إلى «نمط مسبار».'),
              backgroundColor: const Color(0xFF156575),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 5),
            ),
          );
        }
        return;
      }
      if (mounted && !_isSpeechListening) {
        setState(() => _isSpeechListening = true);
      }
    } catch (e) {
      debugPrint('Tasmee listen error: $e');
      // الوضع التلقائي: فشل بدء الاستماع دون نت → جرّب الأونلاين
      // مرة واحدة قبل التحويل إلى مسبار.
      if (_speechMode == TasmeeSpeechMode.auto &&
          _listeningOnDevice == true &&
          !_onlineFallbackTried) {
        _onlineFallbackTried = true;
        if (mounted) {
          setState(() {
            _speechErrorMessage =
                'تعذّر بدء التعرف دون إنترنت — سأحاول أونلاين.';
          });
        }
        _scheduleSpeechRestart();
        return;
      }
      _continuousVoiceActive = false;
      if (mounted) {
        setState(() {
          _isSpeechListening = false;
          _useMisbarFallback = true;
          _speechErrorMessage =
              TasmeeSpeechSettings.describeError(e);
        });
        _loadNextMisbarQuestion();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${TasmeeSpeechSettings.describeError(e)} تم التحويل إلى «نمط مسبار».'),
            backgroundColor: const Color(0xFF156575),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      _isStartingListening = false;
    }
  }

  Future<void> _toggleVoice() async {
    if (_continuousVoiceActive) {
      _continuousVoiceActive = false;
      _speechRestartTimer?.cancel();
      await _speech.stop();
      if (mounted) {
        setState(() => _isSpeechListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إيقاف التسميع الصوتي.'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    // زر الميكروفون داخل الجلسة: كان يبدأ الاستماع دون طلب إذن
    // الميكروفون (الإذن كان يُطلب في _startVoice فقط)؛ فإن سُحب
    // الإذن أثناء الجلسة يفشل البدء برسالة غامضة. اطلبه هنا أيضاً.
    final micStatus = await Permission.microphone.request();
    if (micStatus.isDenied ||
        micStatus.isPermanentlyDenied ||
        micStatus.isRestricted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
              'يرجى منح إذن الميكروفون للتسميع الصوتي، أو استخدم «نمط مسبار» باللمس.'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'الإعدادات',
            textColor: Colors.white,
            onPressed: openAppSettings,
          ),
        ),
      );
      return;
    }
    _continuousVoiceActive = true;
    _onlineFallbackTried = false;
    await _startListeningSession();
  }

  // ---------- معالجة الكلام ومحاذاته مع النص ----------

  void _processSpeechChunk(
    String recognizedText, {
    double? confidence,
    bool isFinal = true,
  }) {
    if (recognizedText.isEmpty) return;
    // النتائج الجزئية للعرض الحي فقط، ولا تُحاذى أبداً: كل جزء
    // متزايد (مثلاً «الحمد» ثم «الحمد لله») كان يُحاذى من جديد
    // من المؤشر الحالي، فتُحسب كلمات صحيحة متخطاة أو مبدّلة وهي
    // صحيحة، ويظهر التسميع معطلاً رغم سماع الجهاز للكلام.
    // المحاذاة تتم على النتيجة النهائية فقط (بعد توقف الكلام).
    if (!isFinal) {
      if (mounted && _liveTranscript != recognizedText) {
        setState(() => _liveTranscript = recognizedText);
      }
      return;
    }
    if (recognizedText == _lastChunk) return;
    _lastChunk = recognizedText;
    if (_currentIndex >= _tokens.length) return;

    // ثقة منخفضة جداً في نتيجة جزئية: لا تُسجَّل كخطأ نهائي أبداً.
    // تُعرض «غير مؤكدة» ويُطلب إعادة قراءة الكلمة الحالية.
    if (confidence != null &&
        confidence < RecitationEngine.minConfidence &&
        !isFinal) {
      if (mounted) {
        setState(() {
          _uncertainBanner =
              'الكلمة غير مؤكدة (ثقة التعرف منخفضة) — أعد قراءتها بصوت أوضح.';
        });
      }
      return;
    }

    var spoken = RecitationEngine.normalizeSpoken(recognizedText)
        // لا تُحذف الكلمات أحادية الحرف: كلمات قرآنية كاملة من حرف
        // واحد موجودة (مثل «قٓ» في أول سورة ق)، وكان فلتر الطول
        // (‎>= 2) يجعلها لا تُطابق أبداً فيتوقف التسميع عندها.
        .where((w) => w.isNotEmpty)
        .toList();
    if (spoken.isEmpty) return;

    // البسملة المنطوقة في بداية سورة ليست من الآية 1: إن كانت
    // الجلسة تبدأ بأول آية في سورة لها بسملة وما زال المؤشر عند
    // أول كلمة، تُحذف كلمات البسملة البادئة قبل المطابقة فلا
    // تُحسب الكلمات الأربع خطأً على أول آية.
    if (_currentIndex == 0 && _sessionStartsWithBasmala) {
      spoken = stripLeadingBasmalaWords(spoken);
      if (spoken.isEmpty) return;
    }

    final alignment = RecitationEngine.align(
      tokens: _tokens,
      startIndex: _currentIndex,
      spokenWords: spoken,
      confidence: confidence,
      isFinal: isFinal,
    );
    if (alignment.results.isEmpty && alignment.extraSpokenWords.isEmpty) {
      return;
    }

    var nextIndex = alignment.nextIndex;
    var correct = 0;
    var skipped = 0;
    var substituted = 0;
    String? alert;
    String? tajweedNote;
    int? firstUncertainPosition;

    for (var i = 0; i < alignment.results.length; i++) {
      final result = alignment.results[i];
      // النتائج بالترتيب ابتداءً من مؤشر الكلمة الحالية.
      final tokenPosition = _currentIndex + i;
      if (result.uncertain) {
        // خطأ غير مؤكد: نتوقف عنده ولا نحتسبه ولا نحتسب ما بعده
        // في هذه الدفعة؛ تبقى الكلمة هي الحالية ليُعيد المستخدم
        // قراءتها، فلا يُسجَّل في «أخطائي» قبل التأكد.
        firstUncertainPosition = i;
        break;
      }
      if (result.isCorrect) {
        correct++;
        _manualRevealed.remove(tokenPosition);
        _mistakeIndices.remove(tokenPosition);
      } else {
        _mistakeIndices.add(tokenPosition);
        _sessionMistakes.add(result);
        if (result.isSkipped) {
          skipped++;
        } else if (result.isSubstituted) {
          substituted++;
          alert =
              'قيل "${result.spokenWord ?? ''}" والصواب "${result.token.rawWord}"';
          tajweedNote = result.tajweedNote;
        }
        unawaited(_logMistake(result));
      }
    }

    // إن وُجد خطأ غير مؤكد، لا نتقدم بعده: نعود إلى موضعه.
    if (firstUncertainPosition != null) {
      nextIndex = _currentIndex + firstUncertainPosition;
    }

    setState(() {
      _currentIndex = nextIndex;
      _correctCount += correct;
      _skippedCount += skipped;
      _substitutedCount += substituted;
      _hintedIndex = null;
      _liveTranscript = '';
      _uncertainBanner = firstUncertainPosition != null
          ? 'الكلمة غير مؤكدة (ثقة التعرف منخفضة) — أعد قراءتها بصوت أوضح.'
          : null;
      if (alert != null) {
        _activeAlert = alert;
        _activeTajweedNote = tajweedNote;
        HapticFeedback.heavyImpact();
        _alertTimer?.cancel();
        _alertTimer = Timer(const Duration(seconds: 5), () {
          if (mounted) {
            setState(() {
              _activeAlert = null;
              _activeTajweedNote = null;
            });
          }
        });
      } else if (alignment.results.isNotEmpty) {
        _activeAlert = null;
        _activeTajweedNote = null;
      }
    });

    if (_useMisbarFallback) _loadNextMisbarQuestion();
    if (nextIndex >= _tokens.length && _tokens.isNotEmpty) _finishSession();
  }

  Future<void> _logMistake(RecitationWordResult result) async {
    final data = ref.read(quranDataProvider).valueOrNull;
    final surahName =
        data == null ? '' : data.surah(result.token.surahNumber).name;
    try {
      await MistakesStore.instance.recordRecitationMistake(
        surahId: result.token.surahNumber,
        surahName: surahName,
        ayahNumber: result.token.ayahNumber,
        page: result.token.page,
        wordIndex: result.token.wordIndexInAyah,
        wordText: result.token.rawWord,
        // RecitationErrorType (محرك المطابقة) ≠ HifzMistakeType
        // (نموذج السجل)؛ تُحوَّل القيم المتقابلة، وextra بلا مقابل
        // في السجل فتُسجَّل unknown.
        type: switch (result.errorType) {
          RecitationErrorType.substituted => HifzMistakeType.substituted,
          RecitationErrorType.skipped => HifzMistakeType.skipped,
          _ => HifzMistakeType.unknown,
        },
        spokenText: result.spokenWord ?? '',
        tajweedNote: result.tajweedNote ?? '',
        // ملف تسجيل الجلسة الصوتي (أو '' إن لم يعمل التسجيل).
        audioPath: _sessionAudioPath ?? '',
      );
    } catch (_) {}
  }

  // ---------- نمط مسبار الاحتياطي ----------

  void _loadNextMisbarQuestion() {
    final data = ref.read(quranDataProvider).valueOrNull;
    if (data == null || _currentIndex >= _tokens.length) {
      setState(() => _misbarQuestion = null);
      return;
    }
    final currentToken = _tokens[_currentIndex];
    final surah = data.surah(currentToken.surahNumber);
    final revealedKeys = <String>{
      for (var i = 0; i < _currentIndex; i++) _tokens[i].key,
    };
    final question = MisbarRecitationService.instance.getNextQuestion(
      pageAyahs: _ayahs,
      surah: surah,
      revealedWordKeys: revealedKeys,
      quranData: data,
    );
    setState(() {
      _misbarQuestion = question;
      _selectedMisbarOptionIndex = null;
    });
  }

  Future<void> _onMisbarOptionSelected(int index) async {
    final question = _misbarQuestion;
    if (question == null || _selectedMisbarOptionIndex != null) return;
    final option = question.options[index];
    final isCorrect =
        await MisbarRecitationService.instance.submitAnswer(
      question: question,
      selectedOption: option,
    );
    setState(() {
      _selectedMisbarOptionIndex = index;
      if (isCorrect) {
        _correctCount++;
        _currentIndex++;
        _hintedIndex = null;
      } else {
        _substitutedCount++;
        final pos = _tokens.indexWhere((t) => t.key == question.wordKey);
        if (pos >= 0) {
          _mistakeIndices.add(pos);
          _activeAlert =
              'الصواب "${question.targetWord}" وليس "${option.word}"';
          _activeTajweedNote = RecitationEngine.tajweedNoteForWord(
            question.targetWord,
          );
        }
      }
    });
    if (_currentIndex >= _tokens.length && _tokens.isNotEmpty) {
      _finishSession();
      return;
    }
    await Future.delayed(const Duration(milliseconds: 600));
    if (mounted && _useMisbarFallback && !_finished) {
      _loadNextMisbarQuestion();
    }
  }

  // ---------- الكشف اليدوي والتلميح ----------

  void _revealCurrentManually() {
    if (_currentIndex >= _tokens.length) return;
    setState(() {
      _manualRevealed.add(_currentIndex);
      _currentIndex++;
      _hintedIndex = null;
    });
    if (_currentIndex >= _tokens.length) _finishSession();
  }

  void _showHint() {
    if (_currentIndex >= _tokens.length) return;
    final target = _tokens[_currentIndex];
    setState(() => _hintedIndex = _currentIndex);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تلميح للكلمة القادمة في الآية (${toArabicDigits(target.ayahNumber)}): تبدأ بحرف "${target.rawWord.isNotEmpty ? target.rawWord[0] : ''}"',
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---------- الواجهة ----------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quranDataAsync = ref.watch(quranDataProvider);
    return Scaffold(
      backgroundColor:
          isDark ? AndalusianPalette.darkBg : const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text('التسميع بالصوت'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: [
          if (_sessionActive && !_finished)
            IconButton(
              tooltip: 'إنهاء الجلسة',
              icon: const Icon(Icons.stop_rounded),
              onPressed: _stopSession,
            ),
          const ThemeToggleButton(),
        ],
      ),
      body: quranDataAsync.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E))),
        error: (err, _) => Center(child: Text('خطأ في تحميل القرآن:\n$err')),
        data: (data) => _showPackGate
            ? _buildArabicPackGate(data)
            : _sessionActive
                ? _buildSession(data)
                : _buildSetup(data),
      ),
    );
  }

  /// بطاقة حالة الحزمة العربية في إعدادات التسميع: تعرض الحالة
  /// (مثبّتة / غير مثبّتة / جارٍ الفحص / غير مدعومة) وزر «تنزيل
  /// الحزمة العربية» عند غيابها. الألوان من ثيم التطبيق فتعمل في
  /// الوضع الليلي والفاتح معاً، وكل الأرقام بالأرقام المشرقية.
  Widget _buildPackStatusCard() {
    final scheme = Theme.of(context).colorScheme;
    switch (_arabicPackStatus) {
      case ArabicPackStatus.checking:
      case ArabicPackStatus.unknown:
        return Card(
          elevation: 0,
          color: scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'جارٍ فحص الحزمة العربية…',
                    style: TextStyle(fontSize: 14, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.installed:
        return Card(
          elevation: 0,
          color: scheme.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'الحزمة العربية مثبّتة — التسميع الصوتي يعمل دون إنترنت',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'أعد الفحص',
                  icon: Icon(
                    Icons.refresh_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                  onPressed: _refreshPackStatus,
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.unsupported:
        return Card(
          elevation: 0,
          color: scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.devices_rounded, color: scheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'التعرف الصوتي غير متوفر على هذا الجهاز — التسميع متاح بنمط مسبار فقط.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.notInstalled:
        return Card(
          elevation: 0,
          color: scheme.errorContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'الحزمة العربية غير مثبّتة — التسميع دون إنترنت لن يعمل حتى تنزّلها، لكن الوضع التلقائي سيعمل أونلاين عند وجود إنترنت.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          fontWeight: FontWeight.bold,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('تنزيل الحزمة العربية'),
                  onPressed: _openPackDownload,
                ),
                const SizedBox(height: 8),
                Text(
                  'التنزيل يحتاج إنترنت مرة واحدة فقط، وبعده يعمل التسميع دون إنترنت تماماً.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
    }
  }

  /// شاشة التنزيل الإلزامية: تظهر بدل إعدادات التسميع عندما يضغط
  /// المستخدم «ابدأ التسميع» والحزمة العربية غير مثبّتة في وضع
  /// «دون إنترنت فقط»، أو في الوضع التلقائي عندما لا توجد حزمة
  /// ولا إنترنت معاً. في الوضع التلقائي مع إنترنت أو في وضع
  /// «أونلاين فقط» لا تظهر هذه الشاشة أبداً — يعمل التسميع
  /// أونلاين دون الحزمة. لا يبدأ أي تسجيل صوتي من هنا؛ الخيارات:
  /// تنزيل الحزمة، أو إعادة الفحص بعد التنزيل، أو المتابعة بنمط
  /// مسبار فقط.
  Widget _buildArabicPackGate(QuranData data) {
    final scheme = Theme.of(context).colorScheme;
    final steps = ArabicSpeechPackService.downloadSteps;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.language_rounded,
                  size: 44,
                  color: scheme.onErrorContainer,
                ),
                const SizedBox(height: 10),
                Text(
                  'التسميع الصوتي يحتاج الحزمة العربية',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'حزمة التعرف الصوتي العربية دون إنترنت غير مثبّتة على جهازك، فلن يسمع التطبيق تلاوتك. التطبيق لا يستطيع تنزيل الحزمة بنفسه لأنها حزمة نظام، لكنه يفتح لك صفحة التنزيل الرسمية — نزّلها مرة واحدة وسيعمل التسميع بعدها دون إنترنت تماماً.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.7,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'خطوات التنزيل:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            color: scheme.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            toArabicDigits(i + 1),
                            style: TextStyle(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            steps[i],
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (i < steps.length - 1) const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.download_rounded),
            label: const Text(
              'تنزيل الحزمة العربية',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _openPackDownload,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('أعد الفحص'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              final installed = await _refreshPackStatus();
              if (!mounted) return;
              if (installed) {
                setState(() => _showPackGate = false);
                await _startSession(data);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'الحزمة العربية ما زالت غير مثبّتة — أكمل التنزيل من صفحة الإعدادات ثم أعد الفحص.',
                    ),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 4),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            icon: const Icon(Icons.quiz_rounded),
            label: const Text('متابعة بنمط مسبار (بدون صوت)'),
            onPressed: () {
              setState(() => _showPackGate = false);
              _startSession(data, forceMisbar: true);
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'التنزيل يحتاج إنترنت مرة واحدة فقط. وإن لم تُفتح صفحة التنزيل تلقائياً، افتحها يدوياً: إعدادات النظام > النظام > اللغات والإدخال > الإدخال الصوتي > التعرف على الكلام دون إنترنت > العربية.',
            style: TextStyle(fontSize: 12, height: 1.7),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSetup(QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surah = data.surah(_selectedSurah);
    final ayahCount = surah.ayahs.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AndalusianPalette.heading(isDark).withAlpha(15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: AndalusianPalette.heading(isDark).withAlpha(40)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'سمّع من حفظك، والآيات تظهر كلمة كلمة',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AndalusianPalette.heading(isDark),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'اختر سورة أو جزءاً أو نطاق آيات، ثم اضغط زر الميكروفون وابدأ القراءة من حفظك. الكلمة لا تظهر إلا بعد نطقها الصحيح، وإن أخطأت نبهك التطبيق في موضع الخطأ.',
                  style: TextStyle(fontSize: 13, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('نطاق التسميع:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          SegmentedButton<_TasmeeScope>(
            segments: const [
              ButtonSegment(
                value: _TasmeeScope.surah,
                label: Text('سورة'),
                icon: Icon(Icons.menu_book_rounded),
              ),
              ButtonSegment(
                value: _TasmeeScope.juz,
                label: Text('جزء'),
                icon: Icon(Icons.auto_stories_rounded),
              ),
            ],
            selected: {_scope},
            onSelectionChanged: (selected) {
              setState(() => _scope = selected.first);
            },
          ),
          const SizedBox(height: 16),
          if (_scope == _TasmeeScope.surah) ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedSurah,
              decoration: const InputDecoration(
                labelText: 'السورة',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final s in data.surahs)
                  DropdownMenuItem(
                    value: s.number,
                    child: Text('${s.name} (${toArabicDigits(s.ayahs.length)} آية)'),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                final count = data.surah(value).ayahs.length;
                setState(() {
                  _selectedSurah = value;
                  _fromAyah = 1;
                  _toAyah = count;
                });
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _fromAyah.clamp(1, ayahCount),
                    decoration: const InputDecoration(
                      labelText: 'من الآية',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var i = 1; i <= ayahCount; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(toArabicDigits(i)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _fromAyah = value;
                        if (_toAyah < _fromAyah) _toAyah = _fromAyah;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _toAyah.clamp(_fromAyah, ayahCount),
                    decoration: const InputDecoration(
                      labelText: 'إلى الآية',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var i = _fromAyah; i <= ayahCount; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(toArabicDigits(i)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _toAyah = value);
                    },
                  ),
                ),
              ],
            ),
          ] else ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedJuz,
              decoration: const InputDecoration(
                labelText: 'الجزء',
                border: OutlineInputBorder(),
              ),
              items: [
                for (var i = 1; i <= 30; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text('الجزء ${toArabicDigits(i)}'),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _selectedJuz = value);
              },
            ),
          ],
          const SizedBox(height: 24),
          // بطاقة حالة الحزمة العربية (إعدادات التسميع): مثبّتة /
          // غير مثبّتة / جارٍ الفحص، مع زر تنزيلها من هنا.
          _buildPackStatusCard(),
          const SizedBox(height: 16),
          // وضع التعرف الصوتي (محفوظ): تلقائي افتراضياً — دون نت
          // إن أمكن، وإلا أونلاين. البوابة الملزمة للحزمة تظهر فقط
          // في وضع «دون إنترنت فقط» أو بلا حزمة ولا إنترنت.
          const Text('وضع التعرف الصوتي:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          SegmentedButton<TasmeeSpeechMode>(
            segments: const [
              ButtonSegment(
                value: TasmeeSpeechMode.auto,
                label: Text('تلقائي'),
                icon: Icon(Icons.auto_awesome_rounded),
              ),
              ButtonSegment(
                value: TasmeeSpeechMode.offlineOnly,
                label: Text('دون إنترنت'),
                icon: Icon(Icons.devices_rounded),
              ),
              ButtonSegment(
                value: TasmeeSpeechMode.onlineOnly,
                label: Text('أونلاين'),
                icon: Icon(Icons.wifi_rounded),
              ),
            ],
            selected: {_speechMode},
            onSelectionChanged: (selected) {
              _changeSpeechMode(selected.first);
            },
          ),
          const SizedBox(height: 8),
          Text(
            _speechMode.hint,
            style: TextStyle(
                fontSize: 12,
                color: AndalusianPalette.textSecondary(isDark),
                height: 1.6),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.mic_rounded),
            label: const Text(
              'ابدأ التسميع',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: const Color(0xFFECE4D1),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _startSession(data),
          ),
          const SizedBox(height: 16),
          Text(
            'ملاحظات النطق والتجويد في التسميع آلية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن. في الوضع التلقائي يعمل التسميع دون إنترنت إن كانت الحزمة العربية مثبّتة، وإلا أونلاين عند وجود إنترنت. صوتك يُعالج على جهازك في وضع دون إنترنت، وعبر خدمة التعرف الصوتي عند الأونلاين.',
            style: TextStyle(
                fontSize: 12,
                color: AndalusianPalette.textSecondary(isDark),
                height: 1.6),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSession(QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_finished) return _buildSummary();
    final progress =
        _tokens.isEmpty ? 0.0 : _currentIndex / _tokens.length;
    final currentAyah = _currentIndex < _tokens.length
        ? _tokens[_currentIndex].ayah
        : _ayahs.isNotEmpty
            ? _ayahs.last
            : null;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _scope == _TasmeeScope.juz
                        ? 'الجزء ${toArabicDigits(_selectedJuz)}'
                        : data.surah(_selectedSurah).name,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AndalusianPalette.heading(isDark),
                    ),
                  ),
                  Text(
                    'الكلمة ${toArabicDigits(_currentIndex + 1)} من ${toArabicDigits(_tokens.length)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AndalusianPalette.darkAccentGold
                          : const Color(0xFF8C6D37),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: isDark
                      ? AndalusianPalette.darkBorder
                      : Colors.grey[200],
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFC5A059),
                  ),
                ),
              ),
              if (currentAyah != null) ...[
                const SizedBox(height: 6),
                Text(
                  'الآية الحالية: ${toArabicDigits(currentAyah.numberInSurah)} · صفحة ${toArabicDigits(currentAyah.page)}',
                  style: TextStyle(fontSize: 12, color: AndalusianPalette.textSecondary(isDark)),
                ),
              ],
            ],
          ),
        ),
        if (_activeAlert != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF3D0C0C)
                  : const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark
                      ? const Color(0xFF7F1D1D)
                      : const Color(0xFFFFCDD2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: Color(0xFFD32F2F), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _activeAlert!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFFF8A80)
                              : const Color(0xFFB71C1C),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_activeTajweedNote != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _activeTajweedNote!,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFFD7CCC8)
                          : const Color(0xFF6D4C41),
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (_uncertainBanner != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF3A2E0A)
                  : const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark
                      ? const Color(0xFF8C6D37)
                      : const Color(0xFFFFE082)),
            ),
            child: Row(
              children: [
                Icon(Icons.help_outline_rounded,
                    color: isDark
                        ? AndalusianPalette.darkAccentGold
                        : const Color(0xFF8C6D37),
                    size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _uncertainBanner!,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? const Color(0xFFFFE082)
                          : const Color(0xFF6D4C41),
                      fontSize: 13,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    // تخطَّ الكلمة الحالية يدوياً (تُكشف دون احتسابها
                    // صحيحة) ثم تابع التسميع.
                    setState(() => _uncertainBanner = null);
                    _revealCurrentManually();
                  },
                  child: const Text('تخطَّ الكلمة'),
                ),
              ],
            ),
          ),
        if (_onDeviceArabicAvailable != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: [
                Icon(
                  _onDeviceArabicAvailable!
                      ? Icons.devices_rounded
                      : Icons.warning_amber_rounded,
                  size: 14,
                  color: _onDeviceArabicAvailable!
                      ? AndalusianPalette.heading(isDark)
                      : const Color(0xFFD32F2F),
                ),
                const SizedBox(width: 4),
                Text(
                  _onDeviceArabicAvailable!
                      ? 'التعرف الصوتي على الجهاز (أوفلاين) — دقته تعتمد على جهازك وحزمة العربية.'
                      : 'الحزمة العربية دون نت غير مثبّتة — في الوضع التلقائي يعمل التسميع أونلاين عند وجود إنترنت.',
                  style: TextStyle(fontSize: 11, color: AndalusianPalette.textSecondary(isDark)),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              Icon(
                _audioRecordingActive
                    ? Icons.fiber_manual_record_rounded
                    : Icons.mic_off_rounded,
                size: 14,
                color: _audioRecordingActive
                    ? const Color(0xFFD32F2F)
                    : AndalusianPalette.textSecondary(isDark),
              ),
              const SizedBox(width: 4),
              Text(
                _audioRecordingActive
                    ? 'يُسجَّل صوتياً الآن — يُحفظ على جهازك فقط لمراجعة أخطائك.'
                    : 'التسجيل الصوتي غير متاح في هذه الجلسة — ستُسجَّل الأخطاء نصاً فقط.',
                style: TextStyle(fontSize: 11, color: AndalusianPalette.textSecondary(isDark)),
              ),
            ],
          ),
        ),
        // وضع الاستماع الحالي ورسالة الخطأ الحقيقية (بدل الصمت):
        // تظهر للمستخدم بأي وضع يعمل التسميع الآن، ولماذا فشل إن فشل.
        if (_listeningOnDevice != null || _speechErrorMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_listeningOnDevice != null)
                  Text(
                    _listeningOnDevice!
                        ? 'وضع التسميع: دون إنترنت'
                        : 'وضع التسميع: أونلاين',
                    style: TextStyle(
                        fontSize: 11,
                        color: AndalusianPalette.textSecondary(isDark)),
                  ),
                if (_speechErrorMessage != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _speechErrorMessage!,
                    style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFD32F2F),
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ],
            ),
          ),
        // النص الحي الذي يسمعه الجهاز الآن (نتيجة جزئية للعرض
        // فقط) — حتى يرى المستخدم أن الميكروفون يعمل قبل أن
        // تتقدم الكلمات عند النتيجة النهائية.
        if (_liveTranscript.isNotEmpty && _continuousVoiceActive)
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              'تسمع الآن: "$_liveTranscript"',
              style: TextStyle(
                  fontSize: 12,
                  color: AndalusianPalette.textSecondary(isDark),
                  fontFamily: 'Uthmani'),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _buildWordsArea(data),
          ),
        ),
        _buildControlBar(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            'دقة التسميع تعتمد على جهازك وحزمة العربية دون نت. '
            'ملاحظات النطق والتجويد آلية وتقديرية وقد تخطئ، '
            'ولا تغني عن القراءة على معلّم متقن.',
            style: TextStyle(
                fontSize: 11,
                color: AndalusianPalette.textSecondary(isDark)),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _buildWordsArea(QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_useMisbarFallback && _misbarQuestion != null) {
      return _buildMisbarCard();
    }
    final widgets = <Widget>[];
    var tokenIndex = 0;
    for (final ayah in _ayahs) {
      final ayahTokens = <Widget>[];
      while (tokenIndex < _tokens.length &&
          _tokens[tokenIndex].ayah.number == ayah.number) {
        ayahTokens.add(_buildWordChip(tokenIndex));
        tokenIndex++;
      }
      widgets.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AndalusianPalette.card(isDark),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: isDark
                    ? AndalusianPalette.darkBorder
                    : const Color(0xFFE5D4A3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 10,
                children: ayahTokens,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  ayahEndMarker(ayah.numberInSurah),
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? AndalusianPalette.darkAccentGold
                        : const Color(0xFF8C6D37),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widgets,
    );
  }

  Widget _buildWordChip(int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final token = _tokens[index];
    final revealed = index < _currentIndex || _manualRevealed.contains(index);
    final isCurrent = index == _currentIndex;
    final isMistake = _mistakeIndices.contains(index);
    final isHinted = _hintedIndex == index;

    Color textColor = AndalusianPalette.textPrimary(isDark);
    Color bgColor = Colors.transparent;
    BoxBorder? border;
    if (isMistake && revealed) {
      textColor = const Color(0xFFB71C1C);
      bgColor = const Color(0xFFFFEBEE);
    } else if (revealed) {
      textColor = AndalusianPalette.heading(isDark);
    }
    if (isCurrent) {
      border = Border.all(color: const Color(0xFFC5A059), width: 1.5);
      bgColor = isDark ? AndalusianPalette.darkModal : const Color(0xFFFFF8E1);
    }
    if (isHinted) {
      bgColor = isDark ? AndalusianPalette.darkModal : const Color(0xFFFFF3E0);
    }

    return GestureDetector(
      onTap: () {
        if (!revealed && index == _currentIndex) _revealCurrentManually();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: border,
        ),
        child: Text(
          revealed ? token.rawWord : '…',
          style: TextStyle(
            fontFamily: 'Uthmani',
            fontSize: 22,
            height: 1.6,
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
            color: revealed
                ? textColor
                : AndalusianPalette.textSecondary(isDark)
                    .withAlpha(isDark ? 120 : 90),
          ),
        ),
      ),
    );
  }

  Widget _buildMisbarCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final question = _misbarQuestion!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AndalusianPalette.card(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isDark
                ? AndalusianPalette.darkBorder
                : const Color(0xFFE5D4A3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'نمط مسبار: اختر الكلمة التالية',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AndalusianPalette.heading(isDark),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'التعرف الصوتي غير متاح حالياً. أكمل التسميع باختيار الكلمة الصحيحة — كل إجابة خاطئة تُسجل في «أخطائي».',
            style: TextStyle(fontSize: 12, color: AndalusianPalette.textSecondary(isDark)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          if (question.contextBefore.isNotEmpty)
            Text(
              question.contextBefore,
              style: TextStyle(
                fontFamily: 'Uthmani',
                fontSize: 20,
                color: AndalusianPalette.textPrimary(isDark),
              ),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          for (var i = 0; i < question.options.length; i++) ...[
            _buildMisbarOption(i, question.options[i]),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildMisbarOption(int index, MisbarOptionItem option) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color borderColor =
        isDark ? AndalusianPalette.darkBorder : const Color(0xFFE5D4A3);
    Color bgColor = AndalusianPalette.card(isDark);
    if (_selectedMisbarOptionIndex != null) {
      if (option.isCorrect) {
        borderColor = const Color(0xFF2E7D32);
        bgColor = const Color(0xFFE8F5E9);
      } else if (index == _selectedMisbarOptionIndex) {
        borderColor = const Color(0xFFD32F2F);
        bgColor = const Color(0xFFFFEBEE);
      }
    }
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor, width: 1.2),
      ),
      color: bgColor,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _selectedMisbarOptionIndex != null
            ? null
            : () => _onMisbarOptionSelected(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Text(
            option.word,
            style: TextStyle(
              fontFamily: 'Uthmani',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AndalusianPalette.textPrimary(isDark),
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _buildControlBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(
                _continuousVoiceActive
                    ? Icons.stop_rounded
                    : Icons.mic_rounded,
              ),
              label: Text(
                _continuousVoiceActive
                    ? (_isSpeechListening ? 'يستمع…' : 'إيقاف التسميع')
                    : 'تسميع صوتي',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _continuousVoiceActive
                    ? const Color(0xFFD32F2F)
                    : const Color(0xFF0B3D2E),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _toggleVoice,
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
            label: const Text('تلميح'),
            onPressed: _showHint,
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.visibility_rounded, size: 18),
            label: const Text('كشف'),
            onPressed: _revealCurrentManually,
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final total = _tokens.length;
    final manual = _manualRevealed.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF0B3D2E),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFFC5A059),
                  size: 48,
                ),
                const SizedBox(height: 10),
                const Text(
                  'ما شاء الله! أتممت التسميع',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'صحيحة: ${toArabicDigits(_correctCount)} · متخطاة: ${toArabicDigits(_skippedCount)} · مبدّلة: ${toArabicDigits(_substitutedCount)} · كُشفت يدوياً: ${toArabicDigits(manual)} · من أصل ${toArabicDigits(total)} كلمة',
                  style: const TextStyle(color: Color(0xFFECE4D1)),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_sessionMistakes.isNotEmpty) ...[
            const Text(
              'أخطاء هذه الجلسة (سُجلت في «أخطائي» للمراجعة):',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            for (final result in _sessionMistakes)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFFE5D4A3)),
                ),
                child: ListTile(
                  title: Text(
                    '${result.token.rawWord} — ${result.errorType?.label ?? ''}',
                    style: const TextStyle(fontFamily: 'Uthmani', fontSize: 17),
                  ),
                  subtitle: Text(
                    result.spokenWord != null && result.spokenWord!.isNotEmpty
                        ? 'قيل: "${result.spokenWord}" · سورة ${toArabicDigits(result.token.surahNumber)} · الآية ${toArabicDigits(result.token.ayahNumber)}'
                        : 'سورة ${toArabicDigits(result.token.surahNumber)} · الآية ${toArabicDigits(result.token.ayahNumber)}',
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ] else
            const Text(
              'ما شاء الله! لا أخطاء في هذه الجلسة.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.format_list_bulleted_rounded),
            label: const Text('عرض سجل «أخطائي»'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: const Color(0xFFECE4D1),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => context.push('/hifz/mistakes'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.replay_rounded),
            label: const Text('إعادة التسميع'),
            onPressed: () {
              final data = ref.read(quranDataProvider).valueOrNull;
              if (data != null) _startSession(data);
            },
          ),
        ],
      ),
    );
  }
}
