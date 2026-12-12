import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/services/app_audio_service.dart';
import '../../data/quran_audio_service.dart';
import '../../data/quran_repository.dart';
import '../../data/tajweed_helper.dart';
import '../../data/tafsir_service.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';
import '../providers/quran_providers.dart';
import '../widgets/mutashabihat_dot.dart';
import '../widgets/mutashabihat_sheet.dart';
import '../widgets/surah_end_ornament.dart';
import '../widgets/surah_revelation_icon.dart';
import 'quran_audio_manager_screen.dart';
import '../../../../services/misbar_recitation_service.dart';
import '../../../hifz/data/arabic_normalizer.dart';
import '../../../hifz/data/recitation_engine.dart';
import '../../../hifz/data/tasmee_listener.dart';
import '../../../hifz/data/tasmee_speech.dart';
import '../../../hifz/data/mistakes_store.dart';
import '../../../hifz/domain/memorization_models.dart';

/// Represents a single word token in sequential recitation mode.
class RecitationWordToken {
  final int globalIndex;
  final Ayah ayah;
  final int wordIndexInAyah;
  final String rawWord;
  final String normalizedWord;

  const RecitationWordToken({
    required this.globalIndex,
    required this.ayah,
    required this.wordIndexInAyah,
    required this.rawWord,
    required this.normalizedWord,
  });

  String get key => '${ayah.number}_$wordIndexInAyah';
}

/// Mushaf-style reader with RTL swiping, authentic golden frame,
/// justified Uthmani text, interactive Ayahs, Tafsir, Tajweed rules, and recitation controls.
class QuranPageScreen extends ConsumerStatefulWidget {
  const QuranPageScreen({
    super.key,
    required this.initialPage,
    this.startRecitation = false,
  });

  final int initialPage;
  final bool startRecitation;

  static const String mp3QuranBaseUrl = 'https://server8.mp3quran.net/afs/';
  static const String ayahAudioBaseUrl =
      'https://cdn.islamic.network/quran/audio/128/ar.alafasy/';

  /// Formats the Surah number into a 3-digit string (e.g. 1 -> '001', 18 -> '018', 114 -> '114')
  /// and returns the complete streaming URL from Mp3Quran servers.
  static String formatSurahAudioUrl(int surahNumber) {
    final formatted = surahNumber.toString().padLeft(3, '0');
    return '$mp3QuranBaseUrl$formatted.mp3';
  }

  /// Formats the global Ayah number and returns the AlQuran.cloud audio URL.
  static String formatAyahAudioUrl(int globalAyahNumber) {
    return '$ayahAudioBaseUrl$globalAyahNumber.mp3';
  }

  @override
  ConsumerState<QuranPageScreen> createState() => _QuranPageScreenState();
}

class _QuranPageScreenState extends ConsumerState<QuranPageScreen> {
  late final PageController _controller;
  late final AudioPlayer _audioPlayer;
  StreamSubscription<PlayerState>? _playerStateSubscription;
  StreamSubscription<int?>? _indexSubscription;

  late int _currentPage;
  int? _currentPlayingAyahIndex;
  int? _stopAfterAyahNumber; // Stop boundary target Ayah number
  bool _isLoadingAudio = false;

  /// إزاحة قائمة التشغيل الحالية داخل الصفحة: عند التشغيل أوفلاين
  /// من آية معينة تُبنى القائمة من الآيات المنزّلة المتتالية فقط،
  /// فيكون مؤشر المشغّل 0 عند آية البدء؛ هذه الإزاحة تترجم مؤشر
  /// المشغّل إلى مؤشر داخل الصفحة لتبقى الآية النشطة وحدّ التوقف
  /// صحيحين. صفر عند تشغيل الصفحة كاملة.
  int _playlistStartPageIndex = 0;

  // Interactive Recitation Mode (وضع التسميع وسجل أخطائي بالتتابع)
  bool _isRecitationMode = false;
  int _currentWordIndex =
      0; // Pointer to current active target word (0 <= _currentWordIndex <= _currentPageTokens.length)
  int? _hintedWordIndex; // Index of hinted word (reveals first letter)
  final Set<int> _mistakeWordIndices =
      {}; // Indices flagged as mistakes / struggled
  final Set<String> _mistakeWordKeys =
      {}; // For quick lookup '${ayah.number}_$wordIndexInAyah'
  List<RecitationWordToken> _currentPageTokens = [];
  int _tokensPage = -1;

  // Misbar Word-Completion Mode (نمط مسبار لاختيار الكلمة التالية)
  bool _isMisbarActive = false;
  MisbarQuestion? _currentMisbarQuestion;
  int? _selectedMisbarOptionIndex;
  Timer? _misbarAutoAdvanceTimer;

  // Speech Recognition for Live Recitation Following — عبر
  // TasmeeListener المشترك: آلة حالات واحدة لكل مسارات التسميع.
  late final TasmeeListener _listener;
  bool _isSpeechListening = false;
  // وضع زر التسميع الحالي: «أوف لاين» هو الأساسي والافتراضي،
  // و«أون لاين» زر آخر مستقل. لا انتقال تلقائياً بينهما.
  TasmeeSpeechMode _speechMode = TasmeeSpeechMode.offlineOnly;
  bool _continuousVoiceActive =
      false; // Remains true until user manually taps "إيقاف"
  /// الوضع المستخدم في الاستماع الحالي (true دون نت، false
  /// أونلاين) — يُعرض للمستخدم أثناء التسميع.
  bool? _listeningOnDevice;
  String _lastSpokenWords = '';
  String? _activeMistakeAlert;
  Timer? _mistakeAlertTimer;
  String _lastTriggeredMistakeSpoken = '';
  StreamSubscription<TasmeeListenerState>? _listenerStateSubscription;
  StreamSubscription<TasmeeListenResult>? _listenerResultSubscription;
  // يكتم إشعار خطأ المستمع لفترة قصيرة أثناء بدء صريح، لأن
  // _startListeningSession يبلّغ عن فشل البدء بنفسه — وإلا ظهر
  // الخطأ مرتين.
  DateTime? _suppressListenerErrorUntil;

  /// يربط واجهة الصفحة بالمستمع المشترك: حالة الاستماع،
  /// النتائج الصوتية، وحالة الخطأ أثناء الجلسة.
  void _subscribeToListener() {
    _listenerStateSubscription = _listener.states.listen((state) {
      if (!mounted) return;
      // تجاهل أحداث حالة قديمة وصلت متأخرة: إن لم تكن حالة
      // المستمع الحالية هي حالة الحدث نفسه فالحدث عالق من
      // محاولة سابقة، وتطبيقه أثناء إعادة محاولة جديدة كان
      // يحوّل الجلسة إلى مسبار خطأً ويقتل المحاولة الجديدة.
      if (state != _listener.state) return;
      setState(() {
        _isSpeechListening = state == TasmeeListenerState.listening;
      });
      if (state == TasmeeListenerState.error &&
          _continuousVoiceActive &&
          _isRecitationMode) {
        final until = _suppressListenerErrorUntil;
        if (until != null && DateTime.now().isBefore(until)) return;
        // يُعاد التحقق بعد 150ms أن الخطأ ما زال قائماً قبل
        // التحويل إلى مسبار: أحداث الحالة تصل متأخرة، وخطأ
        // محاولة سابقة قد يصل أثناء إعادة محاولة جديدة
        // فيقتلها إن طُبّق فوراً. بعد المهلة، إن بدأت محاولة
        // جديدة أو أُوقف الاستماع يُتجاهل الخطأ القديم.
        final failure =
            _listener.lastFailure ?? TasmeeStartFailure.listenRejected;
        Timer(const Duration(milliseconds: 150), () {
          if (!mounted || !_continuousVoiceActive || !_isRecitationMode) {
            return;
          }
          if (_listener.state != TasmeeListenerState.error) return;
          final pageAyahs =
              ref.read(quranDataProvider).valueOrNull?.pages[_currentPage] ??
              const <Ayah>[];
          _switchToMasbarNow(pageAyahs, failure);
        });
      }
    });
    _listenerResultSubscription = _listener.results.listen((result) {
      if (!mounted || !_continuousVoiceActive) return;
      final pageAyahs =
          ref.read(quranDataProvider).valueOrNull?.pages[_currentPage] ??
          const <Ayah>[];
      _lastSpokenWords = result.text;
      _processSpeechRecitation(result.text, pageAyahs);
    });
  }

  Future<void> _toggleVoiceRecitation(
    List<Ayah> pageAyahs, {
    TasmeeSpeechMode? mode,
  }) async {
    final requestedMode = (mode ?? _speechMode).explicitTasmeeMode;
    if (_continuousVoiceActive) {
      if (requestedMode == _speechMode) {
        // ضغط الزر النشط نفسه يوقف الصوت فقط، وتبقى جلسة
        // التسميع وتقدمها كما هما.
        _continuousVoiceActive = false;
        await _listener.stop();
        if (mounted) {
          setState(() {
            _isSpeechListening = false;
            _listeningOnDevice = null;
            _lastSpokenWords = '';
            _activeMistakeAlert = null;
          });
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إيقاف التسميع الصوتي يدوياً.'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      // ضغط الزر الآخر يبدّل إليه صراحةً مع بقاء التقدم.
      _continuousVoiceActive = false;
      await _listener.stop();
      if (mounted) {
        setState(() {
          _isSpeechListening = false;
          _listeningOnDevice = null;
        });
      }
    }

    // إذن الميكروفون صراحةً قبل أي وضع.
    final micStatus = await Permission.microphone.request();
    if (micStatus.isDenied || micStatus.isPermanentlyDenied) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'يرجى منح إذن الميكروفون لتمكين ميزة التسميع الصوتي.',
            ),
            backgroundColor: const Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'الإعدادات',
              textColor: Colors.white,
              onPressed: openAppSettings,
            ),
          ),
        );
      }
      return;
    }

    _speechMode = requestedMode;
    unawaited(TasmeeSpeech.saveMode(requestedMode));
    _continuousVoiceActive = true;
    _listeningOnDevice = null;
    if (mounted) setState(() {});
    await _startListeningSession(pageAyahs, requestedMode);
  }

  void _ensurePageTokens(List<Ayah> pageAyahs) {
    if (_tokensPage == _currentPage && _currentPageTokens.isNotEmpty) return;
    _currentPageTokens = [];
    int globalIdx = 0;
    for (final ayah in pageAyahs) {
      final words = ayah.text.split(RegExp(r'\s+'));
      for (int i = 0; i < words.length; i++) {
        final w = words[i].trim();
        if (w.isEmpty) continue;
        // علامات الوقف المنفصلة ليست كلمات منطوقة.
        if (ArabicNormalizer.normalize(w).isEmpty) continue;
        _currentPageTokens.add(
          RecitationWordToken(
            globalIndex: globalIdx++,
            ayah: ayah,
            wordIndexInAyah: i,
            rawWord: w,
            normalizedWord: ArabicNormalizer.normalize(w),
          ),
        );
      }
    }
    _tokensPage = _currentPage;
  }

  void _resetRecitationState([List<Ayah>? ayahs]) {
    _currentWordIndex = 0;
    _hintedWordIndex = null;
    _mistakeWordIndices.clear();
    _mistakeWordKeys.clear();
    _activeMistakeAlert = null;
    _lastTriggeredMistakeSpoken = '';
    _lastSpokenWords = '';
    _selectedMisbarOptionIndex = null;
    if (ayahs != null) {
      _tokensPage = -1;
      _ensurePageTokens(ayahs);
    }
  }

  void _advanceRecitation([int count = 1]) {
    setState(() {
      _currentWordIndex += count;
      _hintedWordIndex = null;
      if (_currentWordIndex >= _currentPageTokens.length) {
        _currentWordIndex = _currentPageTokens.length;
      }
    });

    if (_currentWordIndex >= _currentPageTokens.length &&
        _currentPageTokens.isNotEmpty &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'ما شاء الله تبارك الله! أتممت تسميع هذه الصفحة بنجاح 🎉',
          ),
          backgroundColor: Color(0xFF0B3D2E),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _startListeningSession(
    List<Ayah> pageAyahs,
    TasmeeSpeechMode mode,
  ) async {
    if (!_continuousVoiceActive || !mounted || !_isRecitationMode) return;
    _ensurePageTokens(pageAyahs);
    if (mounted) setState(() {});

    final online = mode.isOnline;
    final String localeToUse;
    if (online) {
      // زر «أون لاين» مستقل: إنترنت فقط، دون اشتراط الحزمة
      // العربية أو دعم الاستماع المحلي.
      if (!await _hasInternetSafe()) {
        _switchToMasbarNow(pageAyahs, TasmeeStartFailure.noInternet);
        return;
      }
      if (!_continuousVoiceActive || !mounted) return;
      final initFailure = await _listener.ensureInitialized();
      if (initFailure != null) {
        _switchToMasbarNow(pageAyahs, initFailure);
        return;
      }
      if (!_continuousVoiceActive || !mounted) return;
      final locales = await _listener.availableLocales();
      localeToUse =
          TasmeeSpeech.pickArabicLocale(locales.map((l) => l.localeId)) ??
          'ar-SA';
    } else {
      // زر «أوف لاين» الأساسي: استماع محلي فقط، دون فحص
      // إنترنت ودون أي انتقال أونلاين تلقائي.
      final offlineCheck = await _listener.checkOnDeviceSupport();
      if (offlineCheck != null) {
        _switchToMasbarNow(pageAyahs, offlineCheck);
        return;
      }
      if (!_continuousVoiceActive || !mounted) return;
      final locales = await _listener.availableLocales();
      final arabicLocale = TasmeeSpeech.pickArabicLocale(
        locales.map((l) => l.localeId),
      );
      if (arabicLocale == null) {
        _switchToMasbarNow(pageAyahs, TasmeeStartFailure.noArabicLocale);
        return;
      }
      localeToUse = arabicLocale;
    }
    if (!_continuousVoiceActive || !mounted) return;

    _suppressListenerErrorUntil = DateTime.now().add(
      TasmeeSpeech.listenStartTimeout + const Duration(seconds: 3),
    );
    final failure = await _listener.startListening(
      localeId: localeToUse,
      onDevice: !online,
      // إملاء متصل بمهلة صمت طويلة: الاستماع يستمر حتى
      // يوقفه المستخدم بنفسه بزر الإيقاف، ولا ينتهي عند
      // وقفة بين الآيات (وإن أنهته المنصة يُعاد تلقائياً).
      listenMode: TasmeeListenMode.dictation,
      pauseFor: const Duration(seconds: 30),
      listenFor: const Duration(hours: 1),
    );
    if (failure != null) {
      _switchToMasbarNow(pageAyahs, failure);
      return;
    }
    if (mounted && _continuousVoiceActive) {
      setState(() {
        _isMisbarActive = false;
        _currentMisbarQuestion = null;
        _selectedMisbarOptionIndex = null;
        _isSpeechListening = true;
        _listeningOnDevice = !online;
      });
    }
  }

  /// التحويل الفوري إلى نمط مسبار عند تعذّر الوضع المضغوط:
  /// تبقى الجلسة مستمرة باللمس من نفس موضع الكلمة، ويظهر
  /// إجراء صريح لضغط الزر الآخر، دون انتقال تلقائي إليه.
  void _switchToMasbarNow(List<Ayah> pageAyahs, TasmeeStartFailure failure) {
    _continuousVoiceActive = false;
    if (!mounted) return;
    final qData = ref.read(quranDataProvider).valueOrNull;
    setState(() {
      _isSpeechListening = false;
      _listeningOnDevice = null;
      _isMisbarActive = true;
      _selectedMisbarOptionIndex = null;
    });
    if (qData != null) {
      _loadNextMisbarQuestion(pageAyahs, qData);
    }
    final oppositeMode = _speechMode.isOnline
        ? TasmeeSpeechMode.offlineOnly
        : TasmeeSpeechMode.onlineOnly;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          TasmeeSpeech.masbarNoticeFor(failure, online: _speechMode.isOnline),
        ),
        backgroundColor: const Color(0xFF0B3D2E),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        action: failure == TasmeeStartFailure.permissionDenied
            ? SnackBarAction(
                label: 'الإعدادات',
                textColor: Colors.white,
                onPressed: openAppSettings,
              )
            : SnackBarAction(
                label: oppositeMode.isOnline ? 'أون لاين' : 'أوف لاين',
                textColor: Colors.white,
                onPressed: () =>
                    _toggleVoiceRecitation(pageAyahs, mode: oppositeMode),
              ),
      ),
    );
  }

  Future<void> _tryOfflineVoice(List<Ayah> pageAyahs) =>
      _toggleVoiceRecitation(pageAyahs, mode: TasmeeSpeechMode.offlineOnly);

  Future<void> _tryOnlineVoice(List<Ayah> pageAyahs) =>
      _toggleVoiceRecitation(pageAyahs, mode: TasmeeSpeechMode.onlineOnly);

  /// فحص اتصال بمهلة 3 ثوانٍ — `checkConnectivity` لا يعلق
  /// عادة، لكن لا نترك مسار البدء معلقاً على أي استدعاء.
  Future<bool> _hasInternetSafe() async {
    try {
      return await TasmeeSpeech.withTimeout(
        TasmeeSpeech.hasInternet(),
        TasmeeSpeech.connectivityTimeout,
        () => false,
      );
    } catch (_) {
      return false;
    }
  }

  void _processSpeechRecitation(String recognizedText, List<Ayah> pageAyahs) {
    if (recognizedText.isEmpty) return;
    _ensurePageTokens(pageAyahs);
    if (_currentPageTokens.isEmpty ||
        _currentWordIndex >= _currentPageTokens.length)
      return;

    // normalizeSpoken يدمج أسماء الحروف المقطعة كما تُقرأ
    // (ألف لام ميم -> الم، حا ميم -> حم) قبل المطابقة.
    var normalizedSpoken = RecitationEngine.normalizeSpoken(recognizedText);
    if (normalizedSpoken.isEmpty) return;

    // البسملة المنطوقة في بداية سورة ليست من الآية 1 ولا تُحسب
    // خطأً: إن كان المؤشر ما زال عند أول كلمة في الصفحة وكانت
    // الصفحة تبدأ بأول آية في سورة لها بسملة، تُحذف كلمات
    // البسملة البادئة من الكلام المسموع قبل المطابقة.
    if (_currentWordIndex == 0 && _currentPageTokens.isNotEmpty) {
      final firstAyah = _currentPageTokens.first.ayah;
      final qData = ref.read(quranDataProvider).valueOrNull;
      final startsWithBasmala =
          firstAyah.numberInSurah == 1 &&
          qData != null &&
          qData.surah(firstAyah.surahNumber).basmala != null;
      if (startsWithBasmala) {
        normalizedSpoken = stripLeadingBasmalaWords(normalizedSpoken);
        if (normalizedSpoken.isEmpty) return;
      }
    }

    int scanIdx = _currentWordIndex;
    int spokenStart = 0;
    bool advanced = false;

    while (scanIdx < _currentPageTokens.length &&
        spokenStart < normalizedSpoken.length) {
      final target = _currentPageTokens[scanIdx];
      bool match = false;
      for (int i = spokenStart; i < normalizedSpoken.length; i++) {
        if (_wordsMatch(normalizedSpoken[i], target.normalizedWord)) {
          match = true;
          scanIdx++;
          spokenStart = i + 1;
          advanced = true;
          break;
        }
      }
      if (!match) break;
    }

    if (advanced) {
      setState(() {
        _currentWordIndex = scanIdx;
        _hintedWordIndex = null;
        _activeMistakeAlert = null;
        _lastTriggeredMistakeSpoken = '';
      });
      if (_isMisbarActive) {
        final qData = ref.read(quranDataProvider).valueOrNull;
        if (qData != null) _loadNextMisbarQuestion(pageAyahs, qData);
      }
      return;
    }

    // Check if reciter spoke an incorrect word
    if (!advanced &&
        _currentWordIndex < _currentPageTokens.length &&
        normalizedSpoken.isNotEmpty) {
      final latestSpoken = normalizedSpoken.last;
      final currentTarget = _currentPageTokens[_currentWordIndex];

      final matchesCurrent = _wordsMatch(
        latestSpoken,
        currentTarget.normalizedWord,
      );
      final matchesNext =
          (_currentWordIndex + 1 < _currentPageTokens.length) &&
          _wordsMatch(
            latestSpoken,
            _currentPageTokens[_currentWordIndex + 1].normalizedWord,
          );

      if (!matchesCurrent &&
          !matchesNext &&
          latestSpoken.length >= 2 &&
          latestSpoken != _lastTriggeredMistakeSpoken) {
        _triggerRecitationMistake(
          spoken: latestSpoken,
          targetToken: currentTarget,
          pageAyahs: pageAyahs,
        );
      }
    }
  }

  void _triggerRecitationMistake({
    required String spoken,
    required RecitationWordToken targetToken,
    required List<Ayah> pageAyahs,
  }) {
    _lastTriggeredMistakeSpoken = spoken;

    // 1. Shakes / Vibrates the phone (هز الهاتف)
    HapticFeedback.heavyImpact();
    HapticFeedback.vibrate();

    // 2. Mark target word as mistake in red on Quran page
    setState(() {
      _mistakeWordIndices.add(targetToken.globalIndex);
      _mistakeWordKeys.add(targetToken.key);
      _activeMistakeAlert =
          'تنبيه خطأ: قيل "$spoken" والصواب "${targetToken.rawWord}"';
    });

    // 3. Log mistake to MistakesStore for review
    try {
      final mistake = HifzMistake(
        id: '${targetToken.ayah.number}_${targetToken.wordIndexInAyah}_${DateTime.now().millisecondsSinceEpoch}',
        surahId: targetToken.ayah.surahNumber,
        surahName: '',
        ayahNumber: targetToken.ayah.numberInSurah,
        page: targetToken.ayah.page,
        wordIndex: targetToken.wordIndexInAyah,
        wordText: targetToken.rawWord,
        timestamp: DateTime.now(),
        type: HifzMistakeType.substituted,
        spokenText: spoken,
        editDistance: RecitationEngine.levenshteinDistance(
          spoken,
          targetToken.normalizedWord,
        ),
      );
      MistakesStore.instance.addMistake(mistake);
    } catch (_) {}

    // 4. Auto-clear red alert banner after 4 seconds
    _mistakeAlertTimer?.cancel();
    _mistakeAlertTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _activeMistakeAlert != null) {
        setState(() {
          _activeMistakeAlert = null;
          _lastTriggeredMistakeSpoken = '';
        });
      }
    });
  }

  void _revealNextHint(List<Ayah> pageAyahs) {
    _ensurePageTokens(pageAyahs);
    if (_currentWordIndex >= _currentPageTokens.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إكمال جميع كلمات هذه الصفحة!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final target = _currentPageTokens[_currentWordIndex];
    setState(() {
      _hintedWordIndex = _currentWordIndex;
    });

    final firstChar = target.rawWord.isNotEmpty ? target.rawWord[0] : '';
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تلميح للكلمة القادمة في الآية (${toArabicDigits(target.ayah.numberInSurah)}): تبدأ بحرف "$firstChar"',
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  bool _wordsMatch(String spoken, String normWord) {
    // محرك التسميع الموحّد أولاً: الحروف المقطعة بأسمائها،
    // والهيكل الصوتي بلا مدود مع توحيد الحروف المتقاربة.
    if (RecitationEngine.wordsMatch(spoken, normWord)) return true;
    if (spoken.isEmpty || normWord.isEmpty) return false;

    if (spoken.length >= 3 && normWord.length >= 3) {
      if (spoken.contains(normWord) || normWord.contains(spoken)) return true;
    }

    // Handle 'ال' prefix variation
    final sNoAl = spoken.startsWith('ال') ? spoken.substring(2) : spoken;
    final wNoAl = normWord.startsWith('ال') ? normWord.substring(2) : normWord;
    if (sNoAl.isNotEmpty &&
        (sNoAl == wNoAl || sNoAl == normWord || spoken == wNoAl))
      return true;

    // Handle 'و' / 'ف' / 'ب' / 'ل' prefixes
    final sClean =
        (spoken.startsWith('و') ||
            spoken.startsWith('ف') ||
            spoken.startsWith('ب') ||
            spoken.startsWith('ل'))
        ? spoken.substring(1)
        : spoken;
    final wClean =
        (normWord.startsWith('و') ||
            normWord.startsWith('ف') ||
            normWord.startsWith('ب') ||
            normWord.startsWith('ل'))
        ? normWord.substring(1)
        : normWord;
    if (sClean.isNotEmpty &&
        (sClean == wClean || sClean == normWord || spoken == wClean))
      return true;

    // 1-character difference for words >= 4 letters (dialect / phonetic recognizer variations)
    if (spoken.length >= 4 &&
        normWord.length >= 4 &&
        (spoken.length - normWord.length).abs() <= 1) {
      int diff = 0;
      int i = 0, j = 0;
      while (i < spoken.length && j < normWord.length) {
        if (spoken[i] != normWord[j]) {
          diff++;
          if (diff > 1) break;
          if (spoken.length > normWord.length) {
            i++;
          } else if (normWord.length > spoken.length) {
            j++;
          } else {
            i++;
            j++;
          }
        } else {
          i++;
          j++;
        }
      }
      diff += (spoken.length - i) + (normWord.length - j);
      if (diff <= 1) return true;
    }

    return false;
  }

  void _revealNextAyah(List<Ayah> pageAyahs) {
    _ensurePageTokens(pageAyahs);
    if (_currentWordIndex >= _currentPageTokens.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم كشف جميع آيات هذه الصفحة!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final currentAyahNumber = _currentPageTokens[_currentWordIndex].ayah.number;
    int nextIndex = _currentWordIndex;
    while (nextIndex < _currentPageTokens.length &&
        _currentPageTokens[nextIndex].ayah.number == currentAyahNumber) {
      nextIndex++;
    }

    final revealedAyah = _currentPageTokens[_currentWordIndex].ayah;
    setState(() {
      _currentWordIndex = nextIndex;
      _hintedWordIndex = null;
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم كشف الآية (${toArabicDigits(revealedAyah.numberInSurah)})',
          style: const TextStyle(fontFamily: 'Amiri'),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );

    if (_isMisbarActive) {
      final qData = ref.read(quranDataProvider).valueOrNull;
      if (qData != null) _loadNextMisbarQuestion(pageAyahs, qData);
    }
  }

  /// زرّا التسميع في الأعلى: «أوف لاين» الأساسي و«أون لاين»
  /// المستقل. أول ضغط يدخل وضع التسميع ويبدأ بالوضع المضغوط؛
  /// ضغط الزر النشط نفسه يخرج من التسميع، وضغط الزر الآخر
  /// يبدّل إليه مع بقاء التقدم. إن كانت الجلسة في مسبار أو
  /// الصوت متوقفاً يبدأ الزر المضغوط من نفس الموضع.
  Future<void> _toggleRecitationModeForCurrentPage(
    TasmeeSpeechMode mode,
  ) async {
    final requestedMode = mode.explicitTasmeeMode;
    final pageAyahs =
        ref.read(quranDataProvider).valueOrNull?.pages[_currentPage] ??
        const <Ayah>[];
    if (!_isRecitationMode) {
      setState(() {
        _isRecitationMode = true;
        _resetRecitationState(pageAyahs);
        if (_audioPlayer.playing) {
          _audioPlayer.pause();
        }
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تفعيل التسميع ${requestedMode.isOnline ? 'أون لاين' : 'أوف لاين'} للصفحة ${toArabicDigits(_currentPage)} — جارٍ بدء الاستماع…',
            style: const TextStyle(fontFamily: 'Amiri'),
          ),
          backgroundColor: requestedMode.isOnline
              ? const Color(0xFF1565C0)
              : const Color(0xFF0B3D2E),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _toggleVoiceRecitation(pageAyahs, mode: requestedMode);
      return;
    }

    if (_continuousVoiceActive && requestedMode == _speechMode) {
      _continuousVoiceActive = false;
      _misbarAutoAdvanceTimer?.cancel();
      unawaited(_listener.stop());
      setState(() {
        _isRecitationMode = false;
        _isMisbarActive = false;
        _isSpeechListening = false;
        _listeningOnDevice = null;
        _lastSpokenWords = '';
        _activeMistakeAlert = null;
        _resetRecitationState();
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إيقاف التسميع والعودة للقراءة العادية.',
            style: TextStyle(fontFamily: 'Amiri'),
          ),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // تبديل صريح أو إعادة بدء من مسبار/الإيقاف، دون تصفير التقدم.
    await _toggleVoiceRecitation(pageAyahs, mode: requestedMode);
  }

  void _toggleMisbarMode(List<Ayah> pageAyahs, QuranData data) {
    setState(() {
      _isMisbarActive = !_isMisbarActive;
      _selectedMisbarOptionIndex = null;
      if (_isMisbarActive) {
        _loadNextMisbarQuestion(pageAyahs, data);
      } else {
        _currentMisbarQuestion = null;
      }
    });
  }

  void _loadNextMisbarQuestion([List<Ayah>? pageAyahs, QuranData? data]) {
    final qData = data ?? ref.read(quranDataProvider).valueOrNull;
    if (qData == null) return;
    final ayahs = pageAyahs ?? qData.pages[_currentPage] ?? const <Ayah>[];
    if (ayahs.isEmpty) return;
    _ensurePageTokens(ayahs);

    if (_currentWordIndex >= _currentPageTokens.length) {
      setState(() {
        _currentMisbarQuestion = null;
        _selectedMisbarOptionIndex = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'ما شاء الله! أتممت تسميع جميع كلمات هذه الصفحة بنجاح 🎉',
            ),
            backgroundColor: Color(0xFF0B3D2E),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final targetToken = _currentPageTokens[_currentWordIndex];
    final surah = qData.surah(targetToken.ayah.surahNumber);
    final wordsInAyah = targetToken.ayah.text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final startIdx = (targetToken.wordIndexInAyah - 4) >= 0
        ? (targetToken.wordIndexInAyah - 4)
        : 0;
    final prefixWords = (targetToken.wordIndexInAyah <= wordsInAyah.length)
        ? wordsInAyah.sublist(startIdx, targetToken.wordIndexInAyah)
        : <String>[];
    final contextBefore = prefixWords.join(' ');

    final question = MisbarRecitationService.instance
        .createQuestionForTargetWord(
          ayah: targetToken.ayah,
          surah: surah,
          wordIndexInAyah: targetToken.wordIndexInAyah,
          targetWord: targetToken.rawWord,
          contextBefore: contextBefore,
          pageAyahs: ayahs,
          quranData: qData,
        );

    setState(() {
      _currentMisbarQuestion = question;
      _selectedMisbarOptionIndex = null;
    });
  }

  Future<void> _handleMisbarOptionSelected(
    MisbarOptionItem option,
    int optionIndex,
    List<Ayah> pageAyahs,
    QuranData data,
  ) async {
    final question = _currentMisbarQuestion;
    if (question == null || _selectedMisbarOptionIndex != null) return;

    final isCorrect = await MisbarRecitationService.instance.submitAnswer(
      question: question,
      selectedOption: option,
    );
    if (!mounted) return;

    setState(() {
      _selectedMisbarOptionIndex = optionIndex;
    });

    if (isCorrect) {
      HapticFeedback.lightImpact();
      _misbarAutoAdvanceTimer?.cancel();
      _misbarAutoAdvanceTimer = Timer(const Duration(milliseconds: 550), () {
        if (mounted && _isMisbarActive) {
          _advanceRecitation(1);
          _loadNextMisbarQuestion(pageAyahs, data);
        }
      });
    } else {
      HapticFeedback.heavyImpact();
      HapticFeedback.vibrate();
      final targetToken = (_currentWordIndex < _currentPageTokens.length)
          ? _currentPageTokens[_currentWordIndex]
          : null;
      setState(() {
        if (targetToken != null) {
          _mistakeWordIndices.add(targetToken.globalIndex);
          _mistakeWordKeys.add(targetToken.key);
        }
      });

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'إجابة غير صحيحة! الصواب هو: "${question.targetWord}" (تم الحفظ في سجل أخطائي)',
            style: const TextStyle(fontFamily: 'Uthmani'),
          ),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleWordLongPress(
    RecitationWordToken token,
    Surah surah,
  ) async {
    setState(() {
      _mistakeWordIndices.add(token.globalIndex);
      _mistakeWordKeys.add(token.key);
    });

    final mistake = HifzMistake(
      id: '${surah.number}_${token.ayah.numberInSurah}_${token.wordIndexInAyah}_${DateTime.now().millisecondsSinceEpoch}',
      surahId: surah.number,
      surahName: surah.name,
      ayahNumber: token.ayah.numberInSurah,
      page: token.ayah.page,
      wordIndex: token.wordIndexInAyah,
      wordText: token.rawWord,
      timestamp: DateTime.now(),
    );

    await MistakesStore.instance.addMistake(mistake);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تسجيل كلمة "${token.rawWord}" في سجل «أخطائي» لمراجعتها.',
          ),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 2),
          action: SnackBarAction(
            label: 'تراجع',
            textColor: Colors.white,
            onPressed: () {
              setState(() {
                _mistakeWordIndices.remove(token.globalIndex);
                _mistakeWordKeys.remove(token.key);
              });
              MistakesStore.instance.removeMistake(mistake.id);
            },
          ),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _listener = TasmeeListener(recognizer: SpeechToTextRecognizer());
    _subscribeToListener();
    // آخر زر صريح اختاره المستخدم؛ أي «تلقائي» قديم يعني
    // «أوف لاين» الأساسي، لا انتقالاً تلقائياً بين الزرين.
    unawaited(
      TasmeeSpeech.loadMode().then((mode) {
        if (mounted) {
          setState(() => _speechMode = mode.explicitTasmeeMode);
        }
      }),
    );
    _currentPage = widget.initialPage;
    _isRecitationMode = widget.startRecitation;
    _controller = PageController(initialPage: widget.initialPage - 1);
    _audioPlayer = AppAudioService.instance.player;

    _playerStateSubscription = _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed ||
          state.processingState == ProcessingState.idle) {
        if (mounted && _currentPlayingAyahIndex != null) {
          setState(() => _currentPlayingAyahIndex = null);
        }
      }
      if (mounted) setState(() {});
    });

    _indexSubscription = _audioPlayer.currentIndexStream.listen((index) {
      if (!mounted) return;

      final dataAsync = ref.read(quranDataProvider);
      dataAsync.whenData((data) {
        final ayahs = data.pages[_currentPage] ?? const <Ayah>[];

        // مؤشر المشغّل داخل قائمة التشغيل؛ أضف الإزاحة ليصير
        // مؤشراً داخل الصفحة (قائمة أوفلاين قد تبدأ من آية لاحقة).
        final pageIndex = index == null
            ? null
            : index + _playlistStartPageIndex;

        // Check if we hit the Stop Boundary
        if (_stopAfterAyahNumber != null && pageIndex != null) {
          final stopIndex = ayahs.indexWhere(
            (a) => a.number == _stopAfterAyahNumber,
          );
          if (stopIndex != -1 && pageIndex > stopIndex) {
            _audioPlayer.pause();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'تم إيقاف التلاوة تلقائياً عند الآية المحددة للحفظ',
                ),
                duration: Duration(seconds: 2),
              ),
            );
            return;
          }
        }

        setState(() => _currentPlayingAyahIndex = pageIndex);
      });
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lastReadPageProvider.notifier).save(_currentPage);
      ref.read(readingProgressProvider.notifier).markRead(_currentPage);
      if (widget.startRecitation && mounted) {
        final data = ref.read(quranDataProvider).valueOrNull;
        if (data != null) {
          final pageAyahs = data.pages[_currentPage] ?? const <Ayah>[];
          // الدخول التلقائي من سؤال «اقرأ من …» يبدأ بزر
          // «أوف لاين» الأساسي؛ زر «أون لاين» يبقى صريحاً.
          unawaited(
            _toggleVoiceRecitation(
              pageAyahs,
              mode: TasmeeSpeechMode.offlineOnly,
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _continuousVoiceActive = false;
    _mistakeAlertTimer?.cancel();
    _misbarAutoAdvanceTimer?.cancel();
    unawaited(_listener.stop());
    _listenerStateSubscription?.cancel();
    _listenerResultSubscription?.cancel();
    _listener.dispose();
    _playerStateSubscription?.cancel();
    _indexSubscription?.cancel();
    // Do NOT dispose _audioPlayer (shared singleton). Pause if this page was active.
    if (AppAudioService.instance.activeContext == 'quran_page_$_currentPage' &&
        _audioPlayer.playing) {
      _audioPlayer.pause();
    }
    _controller.dispose();
    super.dispose();
  }

  /// Builds a playlist of only the Ayahs on the current active page,
  /// prioritizing bundled assets and locally downloaded files for offline listening.
  // ignore: deprecated_member_use
  Future<ConcatenatingAudioSource> _buildPagePlaylist(List<Ayah> ayahs) async {
    final sources = <AudioSource>[];
    for (final ayah in ayahs) {
      final source = await QuranAudioService.instance.resolveAyahAudioSource(
        ayah,
      );
      sources.add(source);
    }
    // ignore: deprecated_member_use
    return ConcatenatingAudioSource(
      useLazyPreparation: true,
      children: sources,
    );
  }

  /// هل الجهاز بلا اتصال بالشبكة الآن؟ فحص محلي سريع عبر
  /// connectivity_plus (بلا طلب شبكة) ليُبنى التشغيل أوفلاين من
  /// الملفات المنزّلة فقط عند انقطاع النت.
  Future<bool> _isDeviceOffline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return !results.any(
        (r) =>
            r == ConnectivityResult.wifi ||
            r == ConnectivityResult.mobile ||
            r == ConnectivityResult.ethernet ||
            r == ConnectivityResult.vpn,
      );
    } catch (_) {
      return false;
    }
  }

  /// يشغّل أوفلاين من [startIndex] داخل [pageAyahs]: يُبنى
  /// التشغيل من الآيات المنزّلة المتتالية فقط، ويتوقف عند أول
  /// آية غير منزّلة. إن لم تكن آية البدء نفسها منزّلة لا يفشل
  /// بصمت بل يعرض تنزيل السورة؛ وإن انقطع التشغيل جزئياً يُنبَّه
  /// المستخدم ويُعرض عليه تنزيل بقية السورة.
  Future<void> _playOfflinePrefix({
    required List<Ayah> pageAyahs,
    required int startIndex,
    required QuranData data,
    required String targetContext,
  }) async {
    final plan = await QuranAudioService.instance.planOfflineAyahPlayback(
      pageAyahs,
      startIndex,
    );
    if (plan.playable.isEmpty) {
      if (mounted) {
        setState(() => _currentPlayingAyahIndex = null);
        _offerSurahDownload(pageAyahs[startIndex], data);
      }
      return;
    }
    final playlist = await _buildPagePlaylist(plan.playable);
    _playlistStartPageIndex = startIndex;
    await AppAudioService.instance.playSource(
      playlist,
      contextId: targetContext,
      initialIndex: 0,
    );
    if (plan.firstMissingAyah != null && mounted) {
      final lastPlayed = plan.playable.last;
      final missing = plan.firstMissingAyah!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'التشغيل أوفلاين حتى الآية ${toArabicDigits(lastPlayed.numberInSurah)} من سورة ${data.surah(lastPlayed.surahNumber).name} — بقية السورة غير محمّلة',
          ),
          action: SnackBarAction(
            label: 'تنزيل السورة',
            textColor: const Color(0xFFC5A059),
            onPressed: () =>
                _downloadSurahAndPlay(data.surah(missing.surahNumber), missing),
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  /// يعرض تنزيل سورة آية ما بدل الفشل الصامت عند طلب استماعها
  /// أوفلاين وهي غير محمّلة.
  void _offerSurahDownload(Ayah ayah, QuranData data) {
    final surah = data.surah(ayah.surahNumber);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تلاوة هذه الآية غير محمّلة أوفلاين — نزّل سورة ${surah.name} للاستماع بدون نت',
        ),
        action: SnackBarAction(
          label: 'تنزيل السورة',
          textColor: const Color(0xFFC5A059),
          onPressed: () => _downloadSurahAndPlay(surah, ayah),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  /// ينزّل سورة كاملة (ملفات آياتها في المخزن الموحّد) مع حوار
  /// تقدّم، ثم يبدأ الاستماع من [startAyah] فور اكتمال التنزيل.
  Future<void> _downloadSurahAndPlay(Surah surah, Ayah startAyah) async {
    final progress = ValueNotifier<double>(0);
    var failed = false;
    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, value, __) => AlertDialog(
          title: Text('تنزيل سورة ${surah.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: value > 0 ? value : null),
              const SizedBox(height: 12),
              Text('تم تنزيل ${toArabicDigits((value * 100).toInt())}٪'),
            ],
          ),
        ),
      ),
    );
    // يُغلق الحوار من finally عند اكتمال التنزيل؛ لا ننتظر مستقبله
    // هنا حتى لا يعلق التنزيل إن غادر المستخدم الشاشة.
    unawaited(dialogFuture);
    try {
      await QuranAudioService.instance.downloadSurahAyahs(
        surah.ayahs,
        onProgress: (p, _) => progress.value = p,
      );
    } catch (_) {
      failed = true;
    } finally {
      progress.dispose();
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
    if (!mounted) return;
    if (failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذّر تنزيل السورة — تحقق من الاتصال وحاول مجدداً'),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم تنزيل سورة ${surah.name} — بدء الاستماع'),
        duration: const Duration(seconds: 2),
      ),
    );
    await _playFromAyah(startAyah);
  }

  /// Plays from the beginning of the page or resumes.
  Future<void> _playCurrentPage(List<Ayah> ayahs, {int startIndex = 0}) async {
    if (ayahs.isEmpty) return;
    try {
      setState(() => _isLoadingAudio = true);
      if (await _isDeviceOffline()) {
        final data = ref.read(quranDataProvider).valueOrNull;
        if (data != null) {
          await _playOfflinePrefix(
            pageAyahs: ayahs,
            startIndex: startIndex,
            data: data,
            targetContext: 'quran_page_$_currentPage',
          );
          return;
        }
      }
      _playlistStartPageIndex = 0;
      final playlist = await _buildPagePlaylist(ayahs);
      await AppAudioService.instance.playSource(
        playlist,
        contextId: 'quran_page_$_currentPage',
        initialIndex: startIndex,
      );
    } catch (e) {
      debugPrint('Error playing page audio: $e');
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        final isOffline = await QuranAudioService.instance.isPageOffline(ayahs);
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isOffline
                  ? 'تعذر تشغيل الصوت: $e'
                  : 'تلاوة هذه الصفحة غير محملة للاستماع بدون نت. يرجى الاتصال بالإنترنت أو تنزيل التلاوات للاستماع أوفلاين في أي وقت.',
            ),
            action: SnackBarAction(
              label: 'التلاوات أوفلاين',
              textColor: const Color(0xFFC5A059),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const QuranAudioManagerScreen(),
                  ),
                );
              },
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingAudio = false);
    }
  }

  /// Play from a specific Ayah on the current page.
  Future<void> _playFromAyah(Ayah ayah, [List<Ayah>? pageAyahs]) async {
    // 1. Resolve full page ayahs robustly
    List<Ayah> fullPageAyahs = pageAyahs ?? const [];
    if (fullPageAyahs.length <= 1) {
      final qData = ref.read(quranDataProvider).valueOrNull;
      if (qData != null) {
        fullPageAyahs = qData.pages[ayah.page] ?? fullPageAyahs;
      }
    }
    if (fullPageAyahs.isEmpty) return;

    final targetIndex = fullPageAyahs.indexWhere(
      (a) => a.number == ayah.number,
    );
    if (targetIndex == -1) return;

    final targetContext = 'quran_page_${ayah.page}';
    final currentContext = AppAudioService.instance.activeContext;

    setState(() {
      _currentPlayingAyahIndex = targetIndex;
      _isLoadingAudio = true;
    });

    try {
      // Check if the current player already has the exact matching playlist for this page
      final hasMatchingPageLoaded =
          currentContext == targetContext &&
          _audioPlayer.audioSource != null &&
          _audioPlayer.sequence.length == fullPageAyahs.length;

      if (hasMatchingPageLoaded) {
        _playlistStartPageIndex = 0;
        await _audioPlayer.seek(Duration.zero, index: targetIndex);
        await AppAudioService.instance.play();
      } else if (await _isDeviceOffline()) {
        // بلا نت: شغّل الآيات المنزّلة المتتالية فقط من هذه الآية،
        // واعرض تنزيل السورة عند أول آية غير منزّلة بدل الفشل.
        final data = ref.read(quranDataProvider).valueOrNull;
        if (data != null) {
          await _playOfflinePrefix(
            pageAyahs: fullPageAyahs,
            startIndex: targetIndex,
            data: data,
            targetContext: targetContext,
          );
        } else {
          _playlistStartPageIndex = 0;
          final playlist = await _buildPagePlaylist(fullPageAyahs);
          await AppAudioService.instance.playSource(
            playlist,
            contextId: targetContext,
            initialIndex: targetIndex,
          );
        }
      } else {
        // Build playlist and start playing from this exact Ayah index
        _playlistStartPageIndex = 0;
        final playlist = await _buildPagePlaylist(fullPageAyahs);
        await AppAudioService.instance.playSource(
          playlist,
          contextId: targetContext,
          initialIndex: targetIndex,
        );
      }
    } catch (e) {
      debugPrint('Error playing from ayah ${ayah.number}: $e');
      if (mounted) {
        final isOffline = await QuranAudioService.instance.isPageOffline(
          fullPageAyahs,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isOffline
                  ? 'تعذر تشغيل الصوت: $e'
                  : 'تلاوة هذه الصفحة غير محملة للاستماع بدون نت. يرجى الاتصال بالإنترنت أو تنزيل التلاوات للاستماع أوفلاين في أي وقت.',
            ),
            action: SnackBarAction(
              label: 'التلاوات أوفلاين',
              textColor: const Color(0xFFC5A059),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const QuranAudioManagerScreen(),
                  ),
                );
              },
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingAudio = false);
      }
    }
  }

  /// Sets or clears the stop boundary after a specific Ayah.
  void _toggleStopBoundary(Ayah ayah) {
    setState(() {
      if (_stopAfterAyahNumber == ayah.number) {
        _stopAfterAyahNumber = null;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم إلغاء نقطة التوقف')));
      } else {
        _stopAfterAyahNumber = ayah.number;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'سيتم التوقف تلقائياً بعد الآية ${toArabicDigits(ayah.numberInSurah)}',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });
  }

  /// Toggles between Play and Pause for the current active page.
  Future<void> _togglePlayPause(List<Ayah> ayahs) async {
    final isThisPage =
        AppAudioService.instance.activeContext == 'quran_page_$_currentPage';
    final state = _audioPlayer.playerState;

    if (!isThisPage ||
        state.processingState == ProcessingState.idle ||
        state.processingState == ProcessingState.completed ||
        _audioPlayer.audioSource == null) {
      final startIndex =
          (_currentPlayingAyahIndex != null &&
              _currentPlayingAyahIndex! >= 0 &&
              _currentPlayingAyahIndex! < ayahs.length)
          ? _currentPlayingAyahIndex!
          : 0;
      await _playCurrentPage(ayahs, startIndex: startIndex);
    } else if (state.playing) {
      await AppAudioService.instance.pause();
    } else {
      await AppAudioService.instance.play();
    }
  }

  /// Stops playback and resets state.
  Future<void> _stopAudio() async {
    await AppAudioService.instance.stop();
    if (mounted) {
      setState(() {
        _currentPlayingAyahIndex = null;
        _playlistStartPageIndex = 0;
      });
    }
  }

  /// Displays the polished Tafsir BottomSheet for the selected Ayah.
  void _showTafsirBottomSheet(
    BuildContext context,
    Ayah ayah,
    Surah surah, [
    List<Ayah>? pageAyahs,
  ]) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            final currentBookmarks = ref.watch(bookmarksProvider);
            final currentlyBookmarked = currentBookmarks.any(
              (b) => b.ayahNumber == ayah.number,
            );

            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.45,
              maxChildSize: 0.95,
              builder: (_, scrollCtrl) {
                return Directionality(
                  textDirection: TextDirection.rtl,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFFFDFBF7),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 15,
                          offset: Offset(0, -4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    child: Column(
                      children: [
                        // Drag handle
                        Container(
                          width: 44,
                          height: 4.5,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC5A059).withAlpha(120),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),

                        // Header Row
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0B3D2E).withAlpha(18),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.auto_stories_rounded,
                                color: Color(0xFF0B3D2E),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${surah.name} • الآية ${toArabicDigits(ayah.numberInSurah)}',
                                    style: const TextStyle(
                                      fontFamily: 'Amiri',
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0B3D2E),
                                    ),
                                  ),
                                  Text(
                                    'الجزء ${toArabicDigits(ayah.juz)} • صفحة ${toArabicDigits(ayah.page)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF8C6D37),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFC5A059).withAlpha(35),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFC5A059).withAlpha(80),
                                ),
                              ),
                              child: const Text(
                                'التفسير الميسر',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF8C6D37),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.black54,
                                size: 22,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        ),
                        const Divider(
                          color: Color(0xFFE5D4A3),
                          thickness: 1,
                          height: 22,
                        ),

                        // Scrollable content: Ayah box, Quick actions, and Tafsir text
                        Expanded(
                          child: FutureBuilder<String>(
                            future: TafsirService.getTafsirByNumbers(
                              ayah.surahNumber,
                              ayah.numberInSurah,
                            ),
                            builder: (context, snapshot) {
                              final isLoading =
                                  snapshot.connectionState ==
                                  ConnectionState.waiting;
                              final tafsirText =
                                  snapshot.data ??
                                  (isLoading ? '' : 'تعذر تحميل التفسير');

                              return SingleChildScrollView(
                                controller: scrollCtrl,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Ayah Decorative Card
                                    Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFFE5D4A3),
                                          width: 1.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF0B3D2E,
                                            ).withAlpha(8),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontFamily: 'Uthmani',
                                          fontSize: 20,
                                          height: 1.9,
                                          color: Color(0xFF0B3D2E),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 12),

                                    // Action Toolbar Chips
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          // 1. Play Ayah Audio — تُظهر
                                          // علامة أوفلاين إن كان ملف
                                          // الآية منزّلاً (من تنزيل
                                          // السورة الكاملة)، فيعرف
                                          // المستخدم أنها تعمل بدون نت.
                                          FutureBuilder<bool>(
                                            future: QuranAudioService.instance
                                                .isAyahOffline(ayah),
                                            builder: (context, snapshot) {
                                              final offline =
                                                  snapshot.data ?? false;
                                              return ActionChip(
                                                avatar: Icon(
                                                  offline
                                                      ? Icons.cloud_done_rounded
                                                      : Icons
                                                            .play_arrow_rounded,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                                label: Text(
                                                  offline
                                                      ? 'استماع أوفلاين من الآية ${toArabicDigits(ayah.numberInSurah)}'
                                                      : 'استماع من الآية ${toArabicDigits(ayah.numberInSurah)}',
                                                ),
                                                labelStyle: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                                backgroundColor: const Color(
                                                  0xFF1B6B4A,
                                                ),
                                                side: const BorderSide(
                                                  color: Color(0xFFD4AF37),
                                                  width: 0.8,
                                                ),
                                                onPressed: () {
                                                  Navigator.pop(ctx);
                                                  _playFromAyah(
                                                    ayah,
                                                    pageAyahs,
                                                  );
                                                },
                                              );
                                            },
                                          ),
                                          const SizedBox(width: 8),

                                          // 2. Bookmark Ayah
                                          ActionChip(
                                            avatar: Icon(
                                              currentlyBookmarked
                                                  ? Icons.bookmark_rounded
                                                  : Icons
                                                        .bookmark_border_rounded,
                                              color: const Color(0xFF8C6D37),
                                              size: 18,
                                            ),
                                            label: Text(
                                              currentlyBookmarked
                                                  ? 'محفوظة'
                                                  : 'حفظ كعلامة',
                                            ),
                                            labelStyle: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF8C6D37),
                                            ),
                                            backgroundColor: const Color(
                                              0xFFC5A059,
                                            ).withAlpha(20),
                                            side: const BorderSide(
                                              color: Color(0xFFC5A059),
                                              width: 0.6,
                                            ),
                                            onPressed: () {
                                              ref
                                                  .read(
                                                    bookmarksProvider.notifier,
                                                  )
                                                  .toggle(ayah);
                                              setModalState(() {});
                                            },
                                          ),
                                          const SizedBox(width: 8),

                                          // 3. Copy Tafsir
                                          ActionChip(
                                            avatar: const Icon(
                                              Icons.copy_rounded,
                                              color: Color(0xFF0B3D2E),
                                              size: 16,
                                            ),
                                            label: const Text('نسخ التفسير'),
                                            labelStyle: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0B3D2E),
                                            ),
                                            backgroundColor: Colors.white,
                                            side: const BorderSide(
                                              color: Color(0xFFE5D4A3),
                                            ),
                                            onPressed: () {
                                              if (tafsirText.isNotEmpty) {
                                                Clipboard.setData(
                                                  ClipboardData(
                                                    text:
                                                        'سورة ${surah.name} - الآية ${toArabicDigits(ayah.numberInSurah)}:\n"${ayah.text}"\n\nالتفسير الميسر:\n$tafsirText',
                                                  ),
                                                );
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'تم نسخ الآية وتفسيرها بنجاح',
                                                    ),
                                                    duration: Duration(
                                                      seconds: 2,
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                          const SizedBox(width: 8),

                                          // 4. Tajweed Rules
                                          ActionChip(
                                            avatar: const Icon(
                                              Icons.record_voice_over_outlined,
                                              color: Color(0xFF2E7D32),
                                              size: 16,
                                            ),
                                            label: const Text('أحكام التجويد'),
                                            labelStyle: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF2E7D32),
                                            ),
                                            backgroundColor: Colors.white,
                                            side: const BorderSide(
                                              color: Color(0xFFE5D4A3),
                                            ),
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              _showTajweedBottomSheet(
                                                context,
                                                ayah,
                                                surah,
                                              );
                                            },
                                          ),
                                          const SizedBox(width: 8),

                                          // 5. المتشابهات
                                          ActionChip(
                                            avatar: const Icon(
                                              Icons.copy_all_rounded,
                                              color: Color(0xFF6A1B9A),
                                              size: 16,
                                            ),
                                            label: const Text('المتشابهات'),
                                            labelStyle: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF6A1B9A),
                                            ),
                                            backgroundColor: Colors.white,
                                            side: const BorderSide(
                                              color: Color(0xFFE5D4A3),
                                            ),
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              final data = ref
                                                  .read(quranDataProvider)
                                                  .valueOrNull;
                                              if (data != null) {
                                                _showMutashabihatSheet(
                                                  ayah,
                                                  data,
                                                );
                                              }
                                            },
                                          ),
                                          const SizedBox(width: 8),

                                          // 6. Ayah Options Menu
                                          ActionChip(
                                            avatar: const Icon(
                                              Icons.more_horiz_rounded,
                                              color: Color(0xFF0B3D2E),
                                              size: 16,
                                            ),
                                            label: const Text('المزيد'),
                                            labelStyle: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0B3D2E),
                                            ),
                                            backgroundColor: Colors.white,
                                            side: const BorderSide(
                                              color: Color(0xFFE5D4A3),
                                            ),
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              final data = ref
                                                  .read(quranDataProvider)
                                                  .valueOrNull;
                                              if (data != null) {
                                                _showAyahMenu(
                                                  ayah,
                                                  data,
                                                  pageAyahs ?? [ayah],
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 16),

                                    // Tafsir Section Heading
                                    Row(
                                      children: [
                                        Container(
                                          width: 3.5,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFC5A059),
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'شرح وتفسير الآية:',
                                          style: TextStyle(
                                            fontFamily: 'Amiri',
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0B3D2E),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),

                                    // Tafsir Body
                                    if (isLoading)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 36,
                                        ),
                                        child: Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Color(0xFF0B3D2E),
                                          ),
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFAF7EE),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFFE5D4A3,
                                            ).withAlpha(120),
                                          ),
                                        ),
                                        child: SelectableText(
                                          tafsirText,
                                          textAlign: TextAlign.justify,
                                          style: const TextStyle(
                                            fontFamily: 'Amiri',
                                            fontSize: 18,
                                            height: 2.1,
                                            color: Color(0xFF1B2E24),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),

                                    const SizedBox(height: 20),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Displays the Tajweed Rules BottomSheet for the selected Ayah.
  void _showTajweedBottomSheet(BuildContext context, Ayah ayah, Surah surah) {
    final rules = TajweedHelper.analyzeAyah(ayah.text);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFFDFBF7),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.grey[400],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.record_voice_over,
                          color: Color(0xFF0B3D2E),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'أحكام التجويد - الآية ${toArabicDigits(ayah.numberInSurah)} (${surah.name})',
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0B3D2E),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(
                      color: Color(0xFFE5D4A3),
                      thickness: 1,
                      height: 20,
                    ),
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFE5D4A3),
                              ),
                            ),
                            child: Text(
                              '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Uthmani',
                                fontSize: 19,
                                height: 1.8,
                                color: Color(0xFF0B3D2E),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'الأحكام التجويدية المستخرجة:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Color(0xFF0B3D2E),
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final rule in rules)
                            Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: rule.color.withAlpha(80),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: rule.color,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          rule.title,
                                          style: TextStyle(
                                            fontFamily: 'Amiri',
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: rule.color,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      rule.description,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.5,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    if (rule.examples.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        children: [
                                          for (final ex in rule.examples)
                                            Chip(
                                              label: Text(
                                                ex,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: rule.color,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              backgroundColor: rule.color
                                                  .withAlpha(20),
                                              padding: EdgeInsets.zero,
                                              materialTapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Opens the interactive Ayah Context Menu BottomSheet with Tafsir and Tajweed options.
  /// يعرض ورقة «المتشابهات» لآية ما. الضغط على آية شبيهة ينتقل إليها
  /// داخل نفس المصحف (قفز بالصفحة) بدل دفع شاشة جديدة فوقها.
  void _showMutashabihatSheet(Ayah ayah, QuranData data) {
    MutashabihatSheet.show(
      context,
      data: data,
      ayah: ayah,
      onNavigate: (target) {
        if (target.page == _currentPage) return;
        _controller.jumpToPage(target.page - 1);
      },
    );
  }

  void _showAyahMenu(Ayah ayah, QuranData data, List<Ayah> pageAyahs) {
    final surah = data.surah(ayah.surahNumber);
    final bookmarks = ref.read(bookmarksProvider);
    final isBookmarked = bookmarks.any((b) => b.ayahNumber == ayah.number);
    final isStopTarget = _stopAfterAyahNumber == ayah.number;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFFFDFBF7),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Ayah Header Info
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${surah.name} · الآية ${toArabicDigits(ayah.numberInSurah)}',
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                    Text(
                      'صفحة ${toArabicDigits(ayah.page)}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF8C6D37),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Ayah Preview Text
                Container(
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5D4A3)),
                  ),
                  child: Text(
                    '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                    textAlign: TextAlign.justify,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Uthmani',
                      fontSize: 17,
                      height: 1.8,
                      color: Color(0xFF1B2E24),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Option 1: Play from this Ayah
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B3D2E).withAlpha(15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Color(0xFF0B3D2E),
                    ),
                  ),
                  title: const Text(
                    'تشغيل من هذه الآية',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'بدء الاستماع من هذه الآية حتى نهاية الصفحة',
                  ),
                  // علامة أوفلاين إن كان ملف الآية منزّلاً.
                  trailing: FutureBuilder<bool>(
                    future: QuranAudioService.instance.isAyahOffline(ayah),
                    builder: (context, snapshot) {
                      if (snapshot.data != true) {
                        return const SizedBox.shrink();
                      }
                      return const Icon(
                        Icons.cloud_done_rounded,
                        color: Color(0xFF0B3D2E),
                        size: 20,
                      );
                    },
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _playFromAyah(ayah, pageAyahs);
                  },
                ),

                // Option 2: Stop boundary (التوقف بعد هذه الآية)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (isStopTarget ? Colors.red : Colors.amber)
                          .withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isStopTarget
                          ? Icons.cancel_rounded
                          : Icons.pause_circle_outline_rounded,
                      color: isStopTarget
                          ? Colors.red
                          : const Color(0xFF8C6D37),
                    ),
                  ),
                  title: Text(
                    isStopTarget ? 'إلغاء نقطة التوقف' : 'التوقف بعد هذه الآية',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isStopTarget ? Colors.red : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    isStopTarget
                        ? 'إلغاء التوقف التلقائي عند هذه الآية'
                        : 'إيقاف التلاوة تلقائياً عند انتهاء تلاوة هذه الآية (مفيد للحفظ)',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleStopBoundary(ayah);
                  },
                ),

                // Option 3: Tafsir (التفسير)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1565C0).withAlpha(18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: Color(0xFF1565C0),
                    ),
                  ),
                  title: const Text(
                    'التفسير الميسر',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('قراءة شرح وتفسير معاني الآية الكريمة'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showTafsirBottomSheet(context, ayah, surah, pageAyahs);
                  },
                ),

                // Option 4: Tajweed Rules (أحكام التجويد)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32).withAlpha(18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.record_voice_over_rounded,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  title: const Text(
                    'أحكام التجويد',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'بيان القلقلة والمدود والإدغام والإخفاء في الآية',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showTajweedBottomSheet(context, ayah, surah);
                  },
                ),

                // Option 5: المتشابهات
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6A1B9A).withAlpha(18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.copy_all_rounded,
                      color: Color(0xFF6A1B9A),
                    ),
                  ),
                  title: const Text(
                    'المتشابهات',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'عرض الآيات التي تشترك مع هذه الآية في عبارات متطابقة',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showMutashabihatSheet(ayah, data);
                  },
                ),

                // Option 6: Bookmark
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFC5A059).withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isBookmarked
                          ? Icons.bookmark_remove_rounded
                          : Icons.bookmark_add_rounded,
                      color: const Color(0xFFC5A059),
                    ),
                  ),
                  title: Text(
                    isBookmarked
                        ? 'إزالة من العلامات المرجعية'
                        : 'إضافة إلى العلامات المرجعية',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final added = await ref
                        .read(bookmarksProvider.notifier)
                        .toggle(ayah);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          added ? 'تمت إضافة علامة' : 'تمت إزالة العلامة',
                        ),
                      ),
                    );
                  },
                ),

                // Option 6: Copy Ayah
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey.withAlpha(30),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.copy_rounded,
                      color: Colors.black87,
                    ),
                  ),
                  title: const Text(
                    'نسخ الآية الكريمة',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Clipboard.setData(
                      ClipboardData(
                        text:
                            '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ الآية الكريمة')),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTasmeeModeButton(TasmeeSpeechMode mode) {
    final online = mode.isOnline;
    final active =
        _isRecitationMode && _continuousVoiceActive && _speechMode == mode;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: Tooltip(
        message: active
            ? 'إيقاف التسميع ${online ? 'أون لاين' : 'أوف لاين'}'
            : 'تسميع ${online ? 'أون لاين' : 'أوف لاين'}',
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: active
                ? const Color(0xFFD32F2F)
                : online
                ? const Color(0xFF1565C0)
                : const Color(0xFF0B3D2E),
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 0),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          icon: Icon(
            active
                ? Icons.stop_rounded
                : online
                ? Icons.wifi_rounded
                : Icons.wifi_off_rounded,
            size: 14,
          ),
          label: Text(
            online ? 'أون لاين' : 'أوف لاين',
            style: const TextStyle(
              fontFamily: 'Amiri',
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
          onPressed: () => _toggleRecitationModeForCurrentPage(mode),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(quranDataProvider);

    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            'صفحة ${toArabicDigits(_currentPage)}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        actions: [
          _buildTasmeeModeButton(TasmeeSpeechMode.offlineOnly),
          _buildTasmeeModeButton(TasmeeSpeechMode.onlineOnly),
          dataAsync.maybeWhen(
            data: (data) {
              final ayahs = data.pages[_currentPage] ?? const <Ayah>[];
              return PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded),
                tooltip: 'خيارات إضافية',
                onSelected: (val) {
                  if (val == 'audio_manager') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const QuranAudioManagerScreen(),
                      ),
                    );
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'download_page',
                    enabled: false,
                    child: _PageDownloadAction(
                      surahAyahs: surahAyahsForPage(data, ayahs),
                      surahLabel: surahLabelForPage(data, ayahs),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'audio_manager',
                    child: Row(
                      children: [
                        Icon(
                          Icons.download_for_offline_outlined,
                          color: Color(0xFF0B3D2E),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'إدارة التلاوات أوفلاين',
                          style: TextStyle(fontFamily: 'Amiri'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          const ThemeToggleButton(),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: dataAsync.whenOrNull(
        data: (data) {
          final pageAyahs = data.pages[_currentPage] ?? const <Ayah>[];
          if (_isRecitationMode) {
            return _buildRecitationFloatingBar(pageAyahs, data);
          }
          return _buildAudioFloatingWidget(data);
        },
      ),
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('تعذّر تحميل القرآن\n$error')),
        data: (data) {
          final currentPageAyahs = data.pages[_currentPage] ?? const <Ayah>[];
          final activeAyahNumber =
              (_currentPlayingAyahIndex != null &&
                  _currentPlayingAyahIndex! < currentPageAyahs.length)
              ? currentPageAyahs[_currentPlayingAyahIndex!].number
              : null;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              controller: _controller,
              itemCount: QuranRepository.pageCount,
              onPageChanged: (index) {
                final page = index + 1;
                // Automatically stop playback when swiping to a different page
                AppAudioService.instance.stop();
                final ayahs = data.pages[page] ?? const <Ayah>[];
                setState(() {
                  _currentPage = page;
                  _currentPlayingAyahIndex = null;
                  _playlistStartPageIndex = 0;
                  if (_isRecitationMode) {
                    _resetRecitationState(ayahs);
                    if (_isMisbarActive) {
                      _loadNextMisbarQuestion(ayahs, data);
                    }
                  }
                });
                ref.read(lastReadPageProvider.notifier).save(page);
                ref.read(readingProgressProvider.notifier).markRead(page);
              },
              itemBuilder: (context, index) {
                final page = index + 1;
                final pageAyahs = data.pages[page] ?? const <Ayah>[];
                if (page == _currentPage) {
                  _ensurePageTokens(pageAyahs);
                }
                return _MushafPageFrame(
                  page: page,
                  data: data,
                  child: _PageContent(
                    page: page,
                    data: data,
                    activeAyahNumber: page == _currentPage
                        ? activeAyahNumber
                        : null,
                    stopAfterAyahNumber: _stopAfterAyahNumber,
                    onAyahTap: (ayah) => _showTafsirBottomSheet(
                      context,
                      ayah,
                      data.surah(ayah.surahNumber),
                      currentPageAyahs,
                    ),
                    isRecitationMode: _isRecitationMode && page == _currentPage,
                    currentWordIndex: _currentWordIndex,
                    hintedWordIndex: _hintedWordIndex,
                    mistakeWordIndices: _mistakeWordIndices,
                    pageTokens: page == _currentPage
                        ? _currentPageTokens
                        : const [],
                    onActiveWordTap: () {
                      _advanceRecitation(1);
                      if (_isMisbarActive) {
                        _loadNextMisbarQuestion(currentPageAyahs, data);
                      }
                    },
                    onUnreachedWordTap: () {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'يرجى قراءة أو كشف الكلمات بالتوالي بالترتيب كلمة بكلمة.',
                          ),
                          duration: Duration(seconds: 1),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onWordLongPress: (token, surah) {
                      _handleWordLongPress(token, surah);
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildRecitationFloatingBar(List<Ayah> pageAyahs, QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark
        ? AndalusianPalette.darkSurface
        : AndalusianPalette.lightSurface;
    final borderCol = isDark
        ? AndalusianPalette.darkPrimary
        : AndalusianPalette.lightBorder;
    final goldCol = isDark
        ? AndalusianPalette.darkAccentGold
        : AndalusianPalette.lightAccentGold;
    final textCol = isDark
        ? AndalusianPalette.darkTextPrimary
        : AndalusianPalette.lightTextPrimary;

    return SafeArea(
      bottom: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isMisbarActive) ...[
            _buildMisbarQuizCard(pageAyahs, data),
          ] else if (_activeMistakeAlert != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8, left: 16, right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFC62828),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFFFCDD2), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.45),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _activeMistakeAlert!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontFamily: 'Uthmani',
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_isSpeechListening && _lastSpokenWords.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: barBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderCol, width: 1.2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.mic_rounded,
                    color: Colors.redAccent,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  // الوضع المستخدم في الاستماع الحالي.
                  if (_listeningOnDevice != null) ...[
                    Icon(
                      _listeningOnDevice!
                          ? Icons.devices_rounded
                          : Icons.wifi_rounded,
                      color: goldCol,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _listeningOnDevice! ? 'أوف لاين' : 'أون لاين',
                      style: TextStyle(
                        color: goldCol,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      'المسموع: $_lastSpokenWords',
                      style: TextStyle(
                        color: goldCol,
                        fontSize: 13,
                        fontFamily: 'Uthmani',
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: barBg,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: borderCol, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Reset current page recitation
                  IconButton(
                    tooltip: 'إعادة التسميع من أول الصفحة',
                    icon: Icon(Icons.refresh_rounded, color: goldCol, size: 20),
                    onPressed: () {
                      setState(() {
                        _resetRecitationState(pageAyahs);
                        if (_isMisbarActive) {
                          _loadNextMisbarQuestion(pageAyahs, data);
                        }
                      });
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تمت إعادة ضبط التسميع من أول كلمة في الصفحة.',
                          ),
                          duration: Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 2),

                  // زرّا التسميع في الأعلى فقط: «أوف لاين»
                  // الأساسي و«أون لاين» المستقل؛ لا زر تسميع
                  // في هذا الشريط السفلي.

                  // 2. Progressive Ayah Reveal (كشف تدريجي للآيات)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: goldCol,
                      foregroundColor: isDark
                          ? AndalusianPalette.darkBg
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 15),
                    label: const Text(
                      'كشف آية',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                    onPressed: () => _revealNextAyah(pageAyahs),
                  ),
                  const SizedBox(width: 4),

                  // 5. Hint button (تلميح)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: goldCol,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(Icons.lightbulb_rounded, size: 15),
                    label: const Text('تلميح', style: TextStyle(fontSize: 11)),
                    onPressed: () => _revealNextHint(pageAyahs),
                  ),
                  const SizedBox(width: 2),

                  // 6. Hide / Reveal Toggle
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: textCol,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                    ),
                    icon: Icon(
                      _currentWordIndex >= _currentPageTokens.length
                          ? Icons.visibility_off_rounded
                          : Icons.remove_red_eye_rounded,
                      size: 15,
                    ),
                    label: Text(
                      _currentWordIndex >= _currentPageTokens.length
                          ? 'إخفاء'
                          : 'إظهار',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () {
                      setState(() {
                        if (_currentWordIndex >= _currentPageTokens.length) {
                          _resetRecitationState(pageAyahs);
                          if (_isMisbarActive) {
                            _loadNextMisbarQuestion(pageAyahs, data);
                          }
                        } else {
                          _ensurePageTokens(pageAyahs);
                          _currentWordIndex = _currentPageTokens.length;
                          _hintedWordIndex = null;
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMisbarQuizCard(List<Ayah> pageAyahs, QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark
        ? AndalusianPalette.darkSurface
        : AndalusianPalette.lightSurface;
    final borderCol = isDark
        ? AndalusianPalette.darkPrimary
        : AndalusianPalette.lightBorder;
    final goldCol = isDark
        ? AndalusianPalette.darkAccentGold
        : AndalusianPalette.lightAccentGold;
    final textCol = isDark
        ? AndalusianPalette.darkTextPrimary
        : AndalusianPalette.lightTextPrimary;
    final subTextCol = isDark
        ? AndalusianPalette.darkTextSecondary
        : AndalusianPalette.lightTextSecondary;

    final question = _currentMisbarQuestion;
    if (question == null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10, left: 16, right: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: goldCol, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF2E7D32),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'ما شاء الله! كُشفت جميع كلمات هذه الصفحة.',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.bold,
                color: textCol,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => _toggleMisbarMode(pageAyahs, data),
              child: const Text('إغلاق', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10, left: 14, right: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: goldCol, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Row: Badge + Surah & Ayah info + Close
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: goldCol.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: goldCol.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.quiz_rounded, size: 13, color: goldCol),
                      const SizedBox(width: 4),
                      Text(
                        'نمط مسبار',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: goldCol,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${question.surah.name} • الآية ${ayahEndMarker(question.ayah.numberInSurah)}',
                    style: TextStyle(
                      fontFamily: 'Uthmani',
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: textCol,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _isMisbarActive = false),
                  child: Icon(Icons.close_rounded, size: 18, color: subTextCol),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Context Banner: "... [ ؟ ]"
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? AndalusianPalette.darkModal
                    : const Color(0xFFFAF7EE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderCol.withValues(alpha: 0.4)),
              ),
              child: Text(
                question.contextBefore.isNotEmpty
                    ? '﴿ ... ${question.contextBefore} [ ؟ ] ﴾'
                    : '﴿ [ ؟ ] ... ﴾',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Uthmani',
                  fontSize: 17,
                  color: goldCol,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),

            // 4 Smart Arabic Word Options (2x2 Grid)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: question.options.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 2.8,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (context, idx) {
                final opt = question.options[idx];
                final isSelected = _selectedMisbarOptionIndex == idx;
                final isAnswered = _selectedMisbarOptionIndex != null;

                Color btnBg;
                Color btnBorder;
                Color optTextColor;

                if (isAnswered) {
                  if (opt.isCorrect) {
                    btnBg = const Color(0xFF2E7D32); // Green
                    btnBorder = const Color(0xFF81C784);
                    optTextColor = Colors.white;
                  } else if (isSelected) {
                    btnBg = const Color(0xFFD32F2F); // Red
                    btnBorder = const Color(0xFFE57373);
                    optTextColor = Colors.white;
                  } else {
                    btnBg = isDark
                        ? AndalusianPalette.darkModal
                        : const Color(0xFFF5F0E6);
                    btnBorder = borderCol.withValues(alpha: 0.3);
                    optTextColor = subTextCol;
                  }
                } else {
                  btnBg = isDark
                      ? AndalusianPalette.darkModal
                      : const Color(0xFFFAF7EE);
                  btnBorder = borderCol.withValues(alpha: 0.7);
                  optTextColor = textCol;
                }

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: isAnswered
                      ? null
                      : () => _handleMisbarOptionSelected(
                          opt,
                          idx,
                          pageAyahs,
                          data,
                        ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: btnBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: btnBorder,
                        width: isSelected ? 1.8 : 1.0,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      opt.word,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Uthmani',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: optTextColor,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),

            // Bottom Actions: hint, both explicit voice buttons, skip.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 4,
              runSpacing: 2,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                  ),
                  icon: Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 15,
                    color: goldCol,
                  ),
                  label: Text(
                    'تلميح',
                    style: TextStyle(fontSize: 11, color: goldCol),
                  ),
                  onPressed: () {
                    final firstChar = question.targetWord.isNotEmpty
                        ? question.targetWord[0]
                        : '';
                    setState(() {
                      _hintedWordIndex = _currentWordIndex;
                    });
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'تلميح للكلمة التالية: تبدأ بحرف "$firstChar"',
                        ),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                  ),
                  icon: const Icon(
                    Icons.wifi_off_rounded,
                    size: 15,
                    color: Color(0xFF2E7D32),
                  ),
                  label: const Text(
                    'أوف لاين',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF2E7D32),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () => _tryOfflineVoice(pageAyahs),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                  ),
                  icon: const Icon(
                    Icons.wifi_rounded,
                    size: 15,
                    color: Color(0xFF1565C0),
                  ),
                  label: const Text(
                    'أون لاين',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF1565C0),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () => _tryOnlineVoice(pageAyahs),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                  ),
                  icon: Icon(
                    Icons.skip_next_rounded,
                    size: 15,
                    color: subTextCol,
                  ),
                  label: Text(
                    'تخطي',
                    style: TextStyle(fontSize: 11, color: subTextCol),
                  ),
                  onPressed: () {
                    _advanceRecitation(1);
                    _loadNextMisbarQuestion(pageAyahs, data);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioFloatingWidget(QuranData data) {
    final ayahs = data.pages[_currentPage] ?? const <Ayah>[];
    if (ayahs.isEmpty) return const SizedBox.shrink();

    return StreamBuilder<PlayerState>(
      stream: _audioPlayer.playerStateStream,
      builder: (context, snapshot) {
        final playerState = snapshot.data;
        final processingState =
            playerState?.processingState ?? ProcessingState.idle;
        final isPlaying = playerState?.playing ?? false;
        final isBuffering =
            _isLoadingAudio ||
            processingState == ProcessingState.loading ||
            processingState == ProcessingState.buffering;
        final isCompleted = processingState == ProcessingState.completed;

        final isAudioActive =
            processingState != ProcessingState.idle && !isCompleted;

        // If audio is active (playing/paused), show dynamic floating control pill
        if (isAudioActive) {
          final activeAyah =
              (_currentPlayingAyahIndex != null &&
                  _currentPlayingAyahIndex! < ayahs.length)
              ? ayahs[_currentPlayingAyahIndex!]
              : null;

          final isDark = Theme.of(context).brightness == Brightness.dark;
          final pillBg = isDark
              ? AndalusianPalette.darkSurface
              : AndalusianPalette.lightSurface;
          final borderCol = isDark
              ? AndalusianPalette.darkPrimary
              : AndalusianPalette.lightBorder;
          final goldCol = isDark
              ? AndalusianPalette.darkAccentGold
              : AndalusianPalette.lightAccentGold;
          final textCol = isDark
              ? AndalusianPalette.darkTextPrimary
              : AndalusianPalette.lightTextPrimary;
          final subTextCol = isDark
              ? AndalusianPalette.darkTextSecondary
              : AndalusianPalette.lightTextSecondary;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: borderCol, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => _togglePlayPause(ayahs),
                    icon: isBuffering
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: goldCol,
                            ),
                          )
                        : Icon(
                            isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_filled_rounded,
                            size: 34,
                            color: goldCol,
                          ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تلاوة الصفحة (مشاري العفاسي)',
                          style: TextStyle(
                            color: textCol,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          activeAyah != null
                              ? 'الآية ${toArabicDigits(activeAyah.numberInSurah)} (${toArabicDigits((_currentPlayingAyahIndex ?? 0) + 1)} من ${toArabicDigits(ayahs.length)})'
                              : 'صفحة ${toArabicDigits(_currentPage)}',
                          style: TextStyle(
                            color: goldCol,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (_stopAfterAyahNumber != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.stop_circle,
                            size: 11,
                            color: Colors.white,
                          ),
                          SizedBox(width: 2),
                          Text(
                            'حد التوقف',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'إيقاف',
                    icon: Icon(
                      Icons.stop_circle_outlined,
                      color: subTextCol,
                      size: 22,
                    ),
                    onPressed: _stopAudio,
                  ),
                ],
              ),
            ),
          );
        }

        // When audio is stopped/idle: floating bar with Play + Download/Offline state
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final fabBg = isDark
            ? AndalusianPalette.darkSurface
            : AndalusianPalette.lightSurface;
        final fabBorder = isDark
            ? AndalusianPalette.darkPrimary
            : AndalusianPalette.lightBorder;
        final goldCol = isDark
            ? AndalusianPalette.darkAccentGold
            : AndalusianPalette.lightAccentGold;
        final textCol = isDark
            ? AndalusianPalette.darkTextPrimary
            : AndalusianPalette.lightTextPrimary;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.extended(
                heroTag: 'fab_play_page_recitation',
                onPressed: () => _togglePlayPause(ayahs),
                backgroundColor: fabBg,
                foregroundColor: textCol,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                  side: BorderSide(color: fabBorder, width: 1.2),
                ),
                elevation: 4,
                icon: isBuffering
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: goldCol,
                        ),
                      )
                    : Icon(Icons.play_arrow_rounded, color: goldCol, size: 26),
                label: Text(
                  'تلاوة الصفحة ${toArabicDigits(_currentPage)} (العفاسي)',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: textCol,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _PageDownloadFloatingButton(
                surahAyahs: surahAyahsForPage(data, ayahs),
                surahLabel: surahLabelForPage(data, ayahs),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Decorative golden frame mimicking a physical Mushaf page.
class _MushafPageFrame extends StatelessWidget {
  const _MushafPageFrame({
    required this.page,
    required this.data,
    required this.child,
  });

  final int page;
  final QuranData data;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ayahs = data.pages[page] ?? const <Ayah>[];
    final surahName = ayahs.isNotEmpty
        ? data.surah(ayahs.first.surahNumber).name
        : '';
    final juzNumber = ayahs.isNotEmpty ? ayahs.first.juz : 1;

    final frameBg = isDark
        ? AndalusianPalette.darkSurface
        : const Color(0xFFFDFBF7);
    final outerBorder = isDark
        ? AndalusianPalette.darkPrimary
        : const Color(0xFFC5A059);
    final innerBorder = isDark
        ? AndalusianPalette.darkBorder
        : const Color(0xFFE5D4A3);
    final dividerCol = isDark
        ? AndalusianPalette.darkBorder
        : const Color(0xFFE5D4A3);
    final headerCol = isDark
        ? AndalusianPalette.darkAccentGold
        : const Color(0xFF156575);
    final juzCol = isDark
        ? AndalusianPalette.darkTextSecondary
        : const Color(0xFF8C6D37);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: frameBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: outerBorder, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Container(
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: innerBorder, width: 1.0),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          children: [
            // Top Frame Header: Surah Name & Juz Number
            _buildTopHeader(surahName, juzNumber, headerCol, juzCol),
            const SizedBox(height: 6),
            Divider(color: dividerCol, thickness: 1, height: 1),
            const SizedBox(height: 6),

            // Responsive scrollable page content
            Expanded(child: child),

            // Bottom Frame Footer: Page Number in decorative brackets
            const SizedBox(height: 6),
            Divider(color: dividerCol, thickness: 1, height: 1),
            const SizedBox(height: 4),
            _buildBottomFooter(page, juzCol),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(
    String surahName,
    int juzNumber,
    Color headerCol,
    Color juzCol,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          surahName,
          style: TextStyle(
            fontFamily: 'Uthmani',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: headerCol,
          ),
        ),
        Text(
          'الجزء ${toArabicDigits(juzNumber)}',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: juzCol,
          ),
        ),
      ],
    );
  }

  /// تذييل الصفحة: رقم الصفحة بالأرقام المشرقية داخل إطار
  /// مزخرف ذهبي مزدوج (حدّ خارجي وحدّ داخلي) على طراز المصحف.
  Widget _buildBottomFooter(int page, Color juzCol) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFC5A059), width: 1.6),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: const Color(0xFFC5A059).withAlpha(140),
              width: 1,
            ),
          ),
          child: Text(
            toArabicDigits(page),
            style: TextStyle(
              fontFamily: 'Uthmani',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: juzCol,
            ),
          ),
        ),
      ),
    );
  }
}

/// The inner content of a single Mushaf page with continuous justified text,
/// interactive tap handling, active recitation tracking, and Stop Boundary visual indicators.
class _PageContent extends ConsumerWidget {
  const _PageContent({
    required this.page,
    required this.data,
    required this.activeAyahNumber,
    required this.stopAfterAyahNumber,
    required this.onAyahTap,
    this.isRecitationMode = false,
    this.currentWordIndex = 0,
    this.hintedWordIndex,
    this.mistakeWordIndices = const {},
    this.pageTokens = const [],
    this.onActiveWordTap,
    this.onUnreachedWordTap,
    this.onWordLongPress,
  });

  final int page;
  final QuranData data;
  final int? activeAyahNumber;
  final int? stopAfterAyahNumber;
  final ValueChanged<Ayah> onAyahTap;

  final bool isRecitationMode;
  final int currentWordIndex;
  final int? hintedWordIndex;
  final Set<int> mistakeWordIndices;
  final List<RecitationWordToken> pageTokens;
  final VoidCallback? onActiveWordTap;
  final VoidCallback? onUnreachedWordTap;
  final void Function(RecitationWordToken token, Surah surah)? onWordLongPress;

  /// البسملة تُفصل عن نص الآية 1 عند قراءة البيانات (انظر
  /// [splitLeadingBasmala] في quran_text.dart)، فلا حاجة لقصّها هنا.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahs = data.pages[page] ?? const <Ayah>[];
    final bookmarks = ref.watch(bookmarksProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // أرقام الآيات في هذه الصفحة التي لها متشابهات (نقطة زرقاء
    // قبل نص كل منها). تُحسب مرة واحدة للصفحة، والنتيجة محفوظة
    // مؤقتاً داخل mutashabihatAyahNumbers، فإعادة البناء لا
    // تعيد الحساب. والبسملة ليست آية فلا تدخل هنا أصلاً.
    final similarNumbers = mutashabihatAyahNumbers(data, ayahs);

    // Group contiguous ayahs on this page by their Surah
    final groups = <List<Ayah>>[];
    List<Ayah> currentGroup = [];
    int? currentSurah;

    for (final ayah in ayahs) {
      if (currentSurah == null || ayah.surahNumber == currentSurah) {
        currentGroup.add(ayah);
        currentSurah = ayah.surahNumber;
      } else {
        groups.add(currentGroup);
        currentGroup = [ayah];
        currentSurah = ayah.surahNumber;
      }
    }
    if (currentGroup.isNotEmpty) {
      groups.add(currentGroup);
    }

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 4,
        right: 4,
        top: 4,
        bottom: MediaQuery.of(context).padding.bottom + 120,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final group in groups) ...[
            if (group.first.numberInSurah == 1) ...[
              _SurahBanner(surah: data.surah(group.first.surahNumber)),
              if (data.surah(group.first.surahNumber).basmala != null)
                _BismillahBanner(
                  basmala: data.surah(group.first.surahNumber).basmala!,
                ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: isRecitationMode
                  ? Directionality(
                      textDirection: TextDirection.rtl,
                      child: Wrap(
                        textDirection: TextDirection.rtl,
                        alignment: WrapAlignment.start,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        runSpacing: 8,
                        children: [
                          for (final ayah in group) ...[
                            if (similarNumbers.contains(ayah.number))
                              const MutashabihatDot(),
                            ..._buildRecitationWordWidgets(
                              ayah: ayah,
                              surah: data.surah(ayah.surahNumber),
                              isDark: isDark,
                            ),
                            _buildRecitationAyahMarkerWidget(
                              ayah: ayah,
                              isActive: activeAyahNumber == ayah.number,
                              isStopBoundary:
                                  stopAfterAyahNumber == ayah.number,
                              isDark: isDark,
                            ),
                          ],
                        ],
                      ),
                    )
                  : Text.rich(
                      TextSpan(
                        children: [
                          for (final ayah in group) ...[
                            if (similarNumbers.contains(ayah.number))
                              mutashabihatDotSpan,
                            _buildAyahTextSpan(
                              ayah: ayah,
                              isActive: activeAyahNumber == ayah.number,
                              isBookmarked: bookmarks.any(
                                (b) => b.ayahNumber == ayah.number,
                              ),
                              isStopBoundary:
                                  stopAfterAyahNumber == ayah.number,
                              isDark: isDark,
                            ),
                            _buildMarkerTextSpan(
                              ayah: ayah,
                              isActive: activeAyahNumber == ayah.number,
                              isStopBoundary:
                                  stopAfterAyahNumber == ayah.number,
                              isDark: isDark,
                            ),
                          ],
                        ],
                      ),
                      textAlign: TextAlign.justify,
                      textDirection: TextDirection.rtl,
                    ),
            ),
            // زخرفة نهاية السورة على طراز المصحف، كما في الصفحة المرجعية
            // (نهاية سورة الصافات): تظهر بعد آخر آية في السورة فقط.
            if (isLastAyahOfSurah(
              data.surah(group.last.surahNumber),
              group.last,
            ))
              SurahEndOrnament(surah: data.surah(group.last.surahNumber)),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildRecitationWordWidgets({
    required Ayah ayah,
    required Surah surah,
    required bool isDark,
  }) {
    final tokens = pageTokens
        .where((t) => t.ayah.number == ayah.number)
        .toList();
    final widgets = <Widget>[];

    for (final token in tokens) {
      final isRevealed = token.globalIndex < currentWordIndex;
      final isActive = token.globalIndex == currentWordIndex;
      final isMistake = mistakeWordIndices.contains(token.globalIndex);
      final isHinted = hintedWordIndex == token.globalIndex;

      String displayWord;
      Color textColor;
      Color bgColor;
      Border? border;

      if (isRevealed) {
        displayWord = token.rawWord;
        textColor = isMistake
            ? const Color(0xFFD32F2F)
            : (isDark
                  ? AndalusianPalette.darkTextPrimary
                  : const Color(0xFF16222C));
        bgColor = isMistake
            ? const Color(0xFFFFCDD2).withValues(alpha: isDark ? 0.35 : 0.6)
            : Colors.transparent;
        border = isMistake
            ? Border.all(color: const Color(0xFFD32F2F), width: 1.3)
            : null;
      } else if (isActive) {
        if (isHinted) {
          final firstChar = token.rawWord.isNotEmpty ? token.rawWord[0] : '•';
          displayWord = '$firstChar••';
        } else {
          displayWord = '••••';
        }
        textColor = isDark
            ? AndalusianPalette.darkAccentGold
            : const Color(0xFF8C6D37);
        bgColor = isDark
            ? AndalusianPalette.darkModal
            : const Color(0xFFFFF8E1);
        border = Border.all(
          color: const Color(0xFFD4AF37), // Subtle gold border #D4AF37
          width: 1.8,
        );
      } else {
        // Unreached token (index > currentWordIndex)
        displayWord = '••••';
        textColor = isDark
            ? AndalusianPalette.darkAccentGold.withValues(alpha: 0.6)
            : const Color(0xFF8C6D37).withValues(alpha: 0.7);
        bgColor = isDark
            ? AndalusianPalette.darkSurface
            : const Color(0xFFE5D4A3).withValues(alpha: 0.35);
        border = null;
      }

      widgets.add(
        GestureDetector(
          onTap: () {
            if (isActive) {
              onActiveWordTap?.call();
            } else if (!isRevealed) {
              onUnreachedWordTap?.call();
            }
          },
          onLongPress: () {
            onWordLongPress?.call(token, surah);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              border: border,
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              displayWord,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'Uthmani',
                fontSize: 22,
                height: 1.6,
                color: textColor,
                fontWeight: (isActive || isMistake)
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildRecitationAyahMarkerWidget({
    required Ayah ayah,
    required bool isActive,
    required bool isStopBoundary,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      child: Text(
        ' ${ayahEndMarker(ayah.numberInSurah)} ',
        textDirection: TextDirection.rtl,
        style: TextStyle(
          fontFamily: 'Uthmani',
          fontSize: 20,
          color: isStopBoundary
              ? Colors.redAccent
              : (isActive
                    ? (isDark
                          ? AndalusianPalette.darkAccentGold
                          : const Color(0xFF0B3D2E))
                    : (isDark
                          ? AndalusianPalette.darkAccentGold
                          : const Color(0xFF8C6D37))),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  TextSpan _buildAyahTextSpan({
    required Ayah ayah,
    required bool isActive,
    required bool isBookmarked,
    required bool isStopBoundary,
    required bool isDark,
  }) {
    Color? bg;
    if (isActive) {
      bg = isDark
          ? AndalusianPalette.darkPrimary.withValues(alpha: 0.35)
          : const Color(0xFFC8E6C9).withValues(alpha: 0.7);
    } else if (isStopBoundary) {
      bg = const Color(0xFFFFCDD2).withValues(alpha: isDark ? 0.35 : 0.6);
    } else if (isBookmarked) {
      bg = const Color(0xFFE0C37D).withValues(alpha: isDark ? 0.35 : 0.5);
    }

    return TextSpan(
      text: '${ayah.text} ',
      style: TextStyle(
        fontFamily: 'Uthmani',
        fontSize: 22,
        height: 2.1,
        color: isDark
            ? AndalusianPalette.darkTextPrimary
            : const Color(0xFF16222C),
        backgroundColor: bg,
      ),
      recognizer: TapGestureRecognizer()..onTap = () => onAyahTap(ayah),
    );
  }

  TextSpan _buildMarkerTextSpan({
    required Ayah ayah,
    required bool isActive,
    required bool isStopBoundary,
    required bool isDark,
  }) {
    final markerColor = isStopBoundary
        ? Colors.red[700]!
        : (isActive
              ? (isDark
                    ? AndalusianPalette.darkPrimary
                    : const Color(0xFF2E7D32))
              : (isDark
                    ? AndalusianPalette.darkAccentGold
                    : const Color(0xFF9A7B38)));

    return TextSpan(
      children: [
        TextSpan(
          text: '${ayahEndMarker(ayah.numberInSurah)} ',
          style: TextStyle(
            fontFamily: 'Uthmani',
            fontSize: 20,
            color: markerColor,
            fontWeight: FontWeight.bold,
            backgroundColor: isStopBoundary
                ? const Color(0xFFFFCDD2).withValues(alpha: isDark ? 0.35 : 0.6)
                : (isActive
                      ? (isDark
                            ? AndalusianPalette.darkPrimary.withValues(
                                alpha: 0.35,
                              )
                            : const Color(0xFFC8E6C9).withValues(alpha: 0.7))
                      : null),
          ),
          recognizer: TapGestureRecognizer()..onTap = () => onAyahTap(ayah),
        ),
        if (isStopBoundary)
          const TextSpan(text: '🛑 ', style: TextStyle(fontSize: 13)),
      ],
    );
  }
}

/// Decorative golden banner with Makki and Madani visual indicators.
class _SurahBanner extends StatelessWidget {
  const _SurahBanner({required this.surah});

  final Surah surah;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMeccan = surah.revelationType == 'Meccan';
    final revelationLabel = isMeccan ? 'مكية' : 'مدنية';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? AndalusianPalette.darkModal : const Color(0xFFF7F2E4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark
              ? AndalusianPalette.darkPrimary
              : const Color(0xFFC5A059),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            surah.name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Uthmani',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isDark
                  ? AndalusianPalette.darkAccentGold
                  : const Color(0xFF156575),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SurahRevelationIcon(isMeccan: isMeccan, size: 16),
              const SizedBox(width: 4),
              Text(
                '$revelationLabel · ${toArabicDigits(surah.ayahs.length)} آيات',
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 12,
                  color: isDark
                      ? AndalusianPalette.darkTextSecondary
                      : const Color(0xFF8C6D37),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Elegant centered Bismillah calligraphy banner.
///
/// البسملة هنا ترويسة غير مرقّمة في بداية السورة (عدا الفاتحة
/// حيث هي الآية 1، والتوبة حيث لا بسملة) — يمرَّر نصّها من
/// بيانات السورة بعد فصلها عن الآية 1 عند القراءة.
class _BismillahBanner extends StatelessWidget {
  const _BismillahBanner({required this.basmala});

  final String basmala;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Text(
          basmala,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Uthmani',
            fontSize: 21,
            color: isDark
                ? AndalusianPalette.darkTextPrimary
                : const Color(0xFF16222C),
            height: 1.6,
          ),
        ),
      ),
    );
  }
}

/// All ayahs of every Surah appearing on a Mushaf page, in order:
/// the complete Surah(s) of the current page, from the first ayah to
/// the last. A page can span two Surahs (the end of one and the start
/// of the next), so all of them are included.
List<Ayah> surahAyahsForPage(QuranData data, List<Ayah> pageAyahs) {
  final surahNumbers = <int>[];
  for (final ayah in pageAyahs) {
    if (!surahNumbers.contains(ayah.surahNumber)) {
      surahNumbers.add(ayah.surahNumber);
    }
  }
  final all = <Ayah>[];
  for (final n in surahNumbers) {
    all.addAll(data.surah(n).ayahs);
  }
  return all;
}

/// Display label for the Surah(s) of a page, e.g. «سورة البقرة»,
/// or «سورتا البقرة وآل عمران» when the page spans two Surahs.
String surahLabelForPage(QuranData data, List<Ayah> pageAyahs) {
  final names = <String>[];
  for (final ayah in pageAyahs) {
    final name = data.surah(ayah.surahNumber).name;
    if (!names.contains(name)) names.add(name);
  }
  if (names.isEmpty) return 'السورة';
  if (names.length == 1) return 'سورة ${names.first}';
  return 'سورتا ${names.join(' و')}';
}

/// Floating action button for Surah Audio Download with UI states:
/// [Icons.cloud_download], [CircularProgressIndicator], and [Icons.cloud_done].
///
/// The button downloads the **whole Surah** of the current page
/// (all its ayahs, first to last), not just the visible page.
/// Ayahs already on the device are skipped, so a partially
/// downloaded Surah is simply completed.
class _PageDownloadFloatingButton extends StatefulWidget {
  const _PageDownloadFloatingButton({
    required this.surahAyahs,
    required this.surahLabel,
  });

  /// All ayahs of the Surah(s) of the current page.
  final List<Ayah> surahAyahs;

  /// Display label such as «سورة البقرة».
  final String surahLabel;

  @override
  State<_PageDownloadFloatingButton> createState() =>
      _PageDownloadFloatingButtonState();
}

class _PageDownloadFloatingButtonState
    extends State<_PageDownloadFloatingButton> {
  bool _isOffline = false;
  bool _isDownloading = false;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  @override
  void didUpdateWidget(covariant _PageDownloadFloatingButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surahAyahs != widget.surahAyahs) {
      _checkStatus();
    }
  }

  Future<void> _checkStatus() async {
    final offline = await QuranAudioService.instance.isSurahAyahsOffline(
      widget.surahAyahs,
    );
    if (mounted) setState(() => _isOffline = offline);
  }

  Future<void> _download() async {
    setState(() {
      _isDownloading = true;
      _progress = 0.0;
    });

    try {
      await QuranAudioService.instance.downloadSurahAyahs(
        widget.surahAyahs,
        onProgress: (p, status) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _isOffline = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تنزيل تلاوة ${widget.surahLabel} كاملة للاستماع أوفلاين',
            ),
            backgroundColor: const Color(0xFF0B3D2E),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل تنزيل ${widget.surahLabel}: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isDownloading) {
      return Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: Color(0xFF0B3D2E),
          shape: BoxShape.circle,
        ),
        padding: const EdgeInsets.all(9),
        child: CircularProgressIndicator(
          value: _progress > 0 ? _progress : null,
          strokeWidth: 2.5,
          color: const Color(0xFFC5A059),
        ),
      );
    }

    if (_isOffline) {
      return FloatingActionButton.small(
        heroTag: 'fab_download_page_state',
        tooltip: 'تم التنزيل (السورة كاملة جاهزة أوفلاين)',
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFC5A059),
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تلاوة ${widget.surahLabel} محملة بالكامل وتعمل بدون إنترنت',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        },
        child: const Icon(Icons.cloud_done, size: 22),
      );
    }

    return FloatingActionButton.small(
      heroTag: 'fab_download_page_state',
      tooltip: 'تنزيل تلاوة السورة كاملة للاستماع بدون نت',
      backgroundColor: const Color(0xFFC5A059),
      foregroundColor: const Color(0xFF0B3D2E),
      onPressed: _download,
      child: const Icon(Icons.cloud_download, size: 22),
    );
  }
}

/// AppBar Action widget for Surah Audio Download (same whole-Surah
/// behavior as [_PageDownloadFloatingButton]).
class _PageDownloadAction extends StatefulWidget {
  const _PageDownloadAction({
    required this.surahAyahs,
    required this.surahLabel,
  });

  /// All ayahs of the Surah(s) of the current page.
  final List<Ayah> surahAyahs;

  /// Display label such as «سورة البقرة».
  final String surahLabel;

  @override
  State<_PageDownloadAction> createState() => _PageDownloadActionState();
}

class _PageDownloadActionState extends State<_PageDownloadAction> {
  bool _isOffline = false;
  bool _isDownloading = false;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  @override
  void didUpdateWidget(covariant _PageDownloadAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surahAyahs != widget.surahAyahs) {
      _checkStatus();
    }
  }

  Future<void> _checkStatus() async {
    final offline = await QuranAudioService.instance.isSurahAyahsOffline(
      widget.surahAyahs,
    );
    if (mounted) setState(() => _isOffline = offline);
  }

  Future<void> _download() async {
    setState(() {
      _isDownloading = true;
      _progress = 0.0;
    });

    try {
      await QuranAudioService.instance.downloadSurahAyahs(
        widget.surahAyahs,
        onProgress: (p, status) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _isOffline = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تنزيل تلاوة ${widget.surahLabel} كاملة للاستماع أوفلاين',
            ),
            backgroundColor: const Color(0xFF0B3D2E),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل تنزيل ${widget.surahLabel}: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isDownloading) {
      // Spinner + percentage of the whole-Surah download.
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                value: _progress > 0 ? _progress : null,
                strokeWidth: 2,
                color: const Color(0xFFC5A059),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${toArabicDigits((_progress * 100).toInt())}٪',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFFC5A059),
              ),
            ),
          ],
        ),
      );
    }

    if (_isOffline) {
      return IconButton(
        icon: const Icon(Icons.cloud_done, color: Color(0xFFC5A059)),
        tooltip: 'تلاوة السورة كاملة محملة أوفلاين',
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تلاوة ${widget.surahLabel} محملة بالكامل وتعمل بدون إنترنت',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        },
      );
    }

    return IconButton(
      icon: const Icon(Icons.cloud_download),
      tooltip: 'تنزيل تلاوة السورة كاملة للاستماع بدون نت',
      onPressed: _download,
    );
  }
}

/// Alias for QuranPageScreen to support both naming conventions seamlessly.
typedef QuranReadingScreen = QuranPageScreen;
