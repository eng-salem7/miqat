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
/// الصوتي العربية مثبّتة على الجهاز، والتطبيق «يُلزم» بها: لا يبدأ
/// جلسة صوتية دون نت قبل تثبيتها، بل يعرض شاشة تنزيلها أولاً (انظر
/// ArabicSpeechPackService). أندرويد لا يسمح لتطبيق خارجي بتنزيل
/// الحزمة بنفسه، فالتطبيق يفتح صفحة التنزيل الرسمية في إعدادات
/// النظام؛ التنزيل يحتاج إنترنت مرة واحدة فقط، وبعدها يعمل التسميع
/// دون إنترنت تماماً. البديل الوحيد دون الحزمة هو «نمط مسبار».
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
    // «ابدأ التسميع».
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPackStatus();
    });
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

  /// يبدأ جلسة تسميع. الإلزام بالحزمة العربية: إن لم تكن الحزمة
  /// مثبّتة لا يبدأ التسجيل الصوتي أبداً، بل تُعرض شاشة التنزيل
  /// أولاً ([_showPackGate])، والبديل الوحيد هو نمط مسبار
  /// ([forceMisbar] = true) الذي يعمل باللمس دون صوت.
  Future<void> _startSession(
    QuranData data, {
    bool forceMisbar = false,
  }) async {
    if (!forceMisbar) {
      final hasArabic = await _checkOnDeviceArabic();
      if (!hasArabic && mounted) {
        setState(() => _showPackGate = true);
        return;
      }
    }
    final ayahs = _buildAyahs(data);
    if (ayahs.isEmpty) return;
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
      _sessionAudioPath = null;
      _audioRecordingActive = false;
    });
    // يبدأ التسجيل الصوتي قبل التعرف الصوتي (الميكروفون مشترك،
    // والبدء بالتسجيل أولاً يرفع احتمال عملهما معاً). إن فشل
    // التسجيل يستمر التسميع دون تسجيل، وتُسجَّل الأخطاء بنصها فقط.
    final audioPath = await HifzAudioRecorder.instance
        .startSession(surahNumber: _selectedSurah);
    if (mounted) {
      setState(() {
        _sessionAudioPath = audioPath;
        _audioRecordingActive = audioPath != null;
      });
    }
    if (forceMisbar) {
      // بديل الحزمة الوحيد: نمط مسبار باللمس، دون أي تسجيل صوتي.
      if (mounted) {
        setState(() => _useMisbarFallback = true);
        _loadNextMisbarQuestion();
      }
      return;
    }
    await _startVoice();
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

  Future<void> _initSpeechRecognizer() async {
    if (_speechInitializing || _isSpeechAvailable) return;
    _speechInitializing = true;
    try {
      final available = await _speech.initialize(
        onStatus: _onSpeechStatus,
        onError: _onSpeechError,
        debugLogging: false,
      );
      if (mounted) setState(() => _isSpeechAvailable = available);
    } catch (e) {
      debugPrint('Tasmee speech init error: $e');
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
    debugPrint('Tasmee speech error: $error');
    if (!mounted) return;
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
          const SnackBar(
            content: Text(
                'تعذّر التعرف الصوتي بعد عدة محاولات — تم التحويل تلقائياً إلى «نمط مسبار» أوفلاين.'),
            backgroundColor: Color(0xFF156575),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
      _scheduleSpeechRestart();
    } else if (_isSpeechListening) {
      setState(() => _isSpeechListening = false);
    }
  }

  void _scheduleSpeechRestart() {
    if (!_continuousVoiceActive || !_sessionActive || _finished || !mounted) {
      return;
    }
    _speechRestartTimer?.cancel();
    _speechRestartTimer = Timer(const Duration(milliseconds: 300), () {
      if (_continuousVoiceActive && _sessionActive && mounted && !_finished) {
        if (!_speech.isListening && !_isStartingListening) {
          _startListeningSession();
        }
      }
    });
  }

  /// يفحص قبل بدء التسميع إن كانت العربية متوفرة في التعرف الصوتي
  /// على الجهاز (on-device). غيابها يعني أن حزمة اللغة العربية
  /// دون نت غير مثبّتة على الجهاز.
  ///
  /// قيد: مكتبة speech_to_text لا تكشف مباشرة عن وجود حزمة اللغة
  /// دون نت؛ وجود لغة عربية في locales() أفضل إشارة متاحة، وطلب
  /// onDevice: true عند الاستماع هو الضمان الثاني.
  Future<bool> _checkOnDeviceArabic() async {
    if (!_isSpeechAvailable) {
      await _initSpeechRecognizer();
      if (!_isSpeechAvailable) return false;
    }
    try {
      final locales = await _speech.locales();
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
    if (micStatus.isDenied || micStatus.isPermanentlyDenied) {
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

    // فحص توفر العربية على الجهاز قبل بدء الاستماع. الوصول إلى هنا
    // دون حزمة يعني أن حالتها تغيّرت بعد بوابة التنزيل، فشبكة
    // الأمان هنا هي التحويل المباشر إلى نمط مسبار دون حوار.
    final hasArabic = await _checkOnDeviceArabic();
    if (!hasArabic && mounted) {
      setState(() => _useMisbarFallback = true);
      _loadNextMisbarQuestion();
      return;
    }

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
      var localeToUse = 'ar_SA';
      try {
        final locales = await _speech.locales();
        final ar = locales.firstWhere(
          (l) => l.localeId == 'ar_SA',
          orElse: () => locales.firstWhere(
            (l) => l.localeId.startsWith('ar'),
            orElse: () => stt.LocaleName('ar_SA', 'العربية'),
          ),
        );
        localeToUse = ar.localeId;
      } catch (_) {}

      await _speech.listen(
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
          onDevice: true,
        ),
      );
      if (mounted && !_isSpeechListening) {
        setState(() => _isSpeechListening = true);
      }
    } catch (e) {
      debugPrint('Tasmee listen error: $e');
      _continuousVoiceActive = false;
      if (mounted) {
        setState(() {
          _isSpeechListening = false;
          _useMisbarFallback = true;
        });
        _loadNextMisbarQuestion();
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
    _continuousVoiceActive = true;
    await _startListeningSession();
  }

  // ---------- معالجة الكلام ومحاذاته مع النص ----------

  void _processSpeechChunk(
    String recognizedText, {
    double? confidence,
    bool isFinal = true,
  }) {
    if (recognizedText.isEmpty || recognizedText == _lastChunk) return;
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

    final spoken = RecitationEngine.normalizeSpoken(recognizedText)
        .where((w) => w.length >= 2)
        .toList();
    if (spoken.isEmpty) return;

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
                        'الحزمة العربية غير مثبّتة — لن يعمل التسميع الصوتي دون إنترنت حتى تنزّلها.',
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
  /// المستخدم «ابدأ التسميع» والحزمة العربية غير مثبّتة. لا يبدأ
  /// أي تسجيل صوتي من هنا؛ الخيارات: تنزيل الحزمة، أو إعادة
  /// الفحص بعد التنزيل، أو المتابعة بنمط مسبار فقط.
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
            'ملاحظات النطق والتجويد في التسميع آلية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن. التسميع الصوتي يعمل دون إنترنت بشرط تثبيت الحزمة العربية (التنزيل يحتاج إنترنت مرة واحدة فقط)، وصوتك يُعالج على جهازك.',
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
                      : 'العربية دون نت غير مثبّتة على هذا الجهاز — قد تكون دقة التسميع منخفضة.',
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
