import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../services/misbar_recitation_service.dart';
import '../../quran/domain/quran_models.dart';
import '../../quran/domain/quran_text.dart' show stripLeadingBasmalaWords;
import 'arabic_speech_pack.dart';
import 'hifz_audio_recorder.dart';
import 'recitation_engine.dart';
import 'tasmee_listener.dart';
import 'tasmee_speech.dart';

/// مرحلة جلسة التسميع.
enum TasmeeSessionPhase {
  /// إعدادات (اختيار النطاق) قبل بدء الجلسة.
  setup,

  /// جلسة جارية.
  active,

  /// انتهت الجلسة — شاشة الملخص.
  finished,
}

/// وحدة تحكم جلسة تسميع — كل منطق التسميع هنا، والشاشة واجهة
/// رقيقة تعرض حالتها فقط. هذا الفصل هو ما يجعل التسميع قابلاً
/// للاختبار دون جهاز: تُحقن [TasmeeListener] محاكاة وتُختبر
/// المتابعة وكشف الخطأ والتنبيه والعمل دون نت.
///
/// قواعد التصميم:
/// - دون إنترنت أولاً (تصميم التسميع الأوفلاين بأسلوب مسبار
///   القرآن): يُفحص أولاً إن كان الاستماع المحلي ممكناً
///   (تهيئة + لغة عربية)، فإن نجح يبدأ الاستماع دون نت.
///   وإن تعذّر دون نت لأي سبب — حزمة مفقودة، لغة غير مدعومة،
///   تهيئة فاشلة، مهلة بدء — تنتقل الجلسة فوراً إلى نمط
///   مسبار التفاعلي دون توقف ودون طلب إنترنت ودون شاشة
///   خطأ عامة؛ والأونلاين خيار لاحق صريح فقط من داخل مسبار
///   ([tryOnlineVoice])، وليس محاولة تلقائية قبل مسبار.
/// - التسجيل الصوتي يبدأ فقط بعد تأكيد بدء الاستماع، وعند أي
///   تعارض ميكروفون يُوقف التسجيل وتُعاد محاولة الاستماع دونه.
/// - النتائج الجزئية للمتابعة الحية فقط (تظليل الكلمات أثناء
///   التلاوة)، والتثبيت والمحاسبة على النتائج النهائية فقط.
class TasmeeSessionController extends ChangeNotifier {
  TasmeeSessionController({
    required TasmeeListener listener,
    Future<String?> Function({required int surahNumber})? startRecording,
    Future<String?> Function()? stopRecording,
    Future<void> Function({
      required RecitationWordResult result,
      required String audioPath,
      required String surahName,
    })? onMistake,
    void Function()? onErrorAlert,
  })  : _listener = listener,
        _startRecording =
            startRecording ?? HifzAudioRecorder.instance.startSession,
        _stopRecording =
            stopRecording ?? HifzAudioRecorder.instance.stopSession,
        _onMistake = onMistake,
        _onErrorAlert = onErrorAlert {
    _listener.states.listen(_onListenerState);
    _listener.results.listen(_onListenResult);
  }

  final TasmeeListener _listener;
  final Future<String?> Function({required int surahNumber}) _startRecording;
  final Future<String?> Function() _stopRecording;
  final Future<void> Function({
    required RecitationWordResult result,
    required String audioPath,
    required String surahName,
  })? _onMistake;
  final void Function()? _onErrorAlert;

  // ---------- حالة الجلسة ----------

  TasmeeSessionPhase _phase = TasmeeSessionPhase.setup;
  TasmeeSessionPhase get phase => _phase;

  List<Ayah> _ayahs = [];
  List<Ayah> get ayahs => List.unmodifiable(_ayahs);

  List<RecitationToken> _tokens = [];
  List<RecitationToken> get tokens => List.unmodifiable(_tokens);

  int _currentIndex = 0;
  int get currentIndex => _currentIndex;

  int get totalWords => _tokens.length;
  double get progress =>
      _tokens.isEmpty ? 0.0 : _currentIndex / _tokens.length;

  Ayah? get currentAyah => _currentIndex < _tokens.length
      ? _tokens[_currentIndex].ayah
      : _ayahs.isNotEmpty
          ? _ayahs.last
          : null;

  /// مؤشرات الكلمات التي كُشفت يدوياً (تلميح/كشف) لا بالنطق الصحيح.
  final Set<int> _manualRevealed = {};
  Set<int> get manualRevealed => Set.unmodifiable(_manualRevealed);

  final Set<int> _mistakeIndices = {};
  Set<int> get mistakeIndices => Set.unmodifiable(_mistakeIndices);

  int? _hintedIndex;
  int? get hintedIndex => _hintedIndex;

  int _correctCount = 0;
  int get correctCount => _correctCount;

  int _skippedCount = 0;
  int get skippedCount => _skippedCount;

  int _substitutedCount = 0;
  int get substitutedCount => _substitutedCount;

  final List<RecitationWordResult> _sessionMistakes = [];
  List<RecitationWordResult> get sessionMistakes =>
      List.unmodifiable(_sessionMistakes);

  String? _activeAlert;
  String? get activeAlert => _activeAlert;

  String? _activeTajweedNote;
  String? get activeTajweedNote => _activeTajweedNote;

  Timer? _alertTimer;

  String? _uncertainBanner;
  String? get uncertainBanner => _uncertainBanner;

  /// نص حي (جزئي) لما يسمعه الجهاز الآن — للعرض فقط.
  String _liveTranscript = '';
  String get liveTranscript => _liveTranscript;

  /// كم كلمة متوقعة سُمعت في النتيجة الجزئية الحالية (تظليل حي).
  int _liveMatchedCount = 0;
  int get liveMatchedCount => _liveMatchedCount;

  bool _liveComplete = true;
  bool get liveComplete => _liveComplete;

  /// متى سُمعت كل كلمة متوقعة أول مرة في نتيجة جزئية (بمؤشرها
  /// في [_tokens]) — أساس المدة الزمنية التقريبية لكل كلمة
  /// (من أول سماعها إلى أول سماع الكلمة التالية) التي تغذّي
  /// ملاحظة التجويد الزمنية (طول المد/الغنة). محاذاة تقريبية
  /// من النتائج الجزئية، لا توقيت صوتي دقيق.
  final Map<int, DateTime> _liveWordFirstSeenAt = {};

  // ---------- حالة الصوت ----------

  TasmeeListenerState _listeningState = TasmeeListenerState.idle;
  TasmeeListenerState get listeningState => _listeningState;

  /// هل زر الصوت مفعّل (يريد المستخدم الاستماع)؟
  bool _voiceEnabled = false;
  bool get voiceEnabled => _voiceEnabled;

  bool get isListening =>
      _listeningState == TasmeeListenerState.listening;

  /// آخر رسالة خطأ تعرف صوتي تُعرض للمستخدم داخل الجلسة.
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// آخر سبب فشل صوتي (ليعرض زر «تنزيل الحزمة» عند غيابها مثلاً).
  TasmeeStartFailure? _lastVoiceFailure;
  TasmeeStartFailure? get lastVoiceFailure => _lastVoiceFailure;

  /// مستوى صوت الميكروفون الحي (لعدّاد الميكروفون في الواجهة).
  Stream<double> get soundLevels => _listener.soundLevels;

  /// هل يعمل الاستماع الحالي دون نت (true) أم أونلاين (false)؟
  bool? _listeningOnDevice;
  bool? get listeningOnDevice => _listeningOnDevice;

  /// هل يستمع دون أن يلتقط الميكروفون أي صوت منذ 5 ثوانٍ؟
  bool _micSilent = false;
  bool get micSilent => _micSilent;

  Timer? _silenceTimer;

  /// مسار تسجيل الجلسة الصوتي (m4a محلي)، أو null إن تعذّر.
  String? _sessionAudioPath;
  String? get sessionAudioPath => _sessionAudioPath;

  bool _audioRecordingActive = false;
  bool get audioRecordingActive => _audioRecordingActive;

  /// هل أُوقف تسجيل الجلسة لإصلاح تعارض الميكروفون؟ مرة واحدة
  /// لكل جلسة.
  bool _recorderStoppedForSpeech = false;

  // ---------- نمط مسبار ----------

  bool _useMisbar = false;
  bool get useMisbar => _useMisbar;

  /// true عندما انتقلت الجلسة إلى مسبار تلقائياً لتعذّر الصوت
  /// دون نت (لا باختيار المستخدم) — فيُعرض إشعار التحويل.
  bool _masbarAuto = false;
  bool get masbarAuto => _masbarAuto;

  /// إشعار التحويل الفوري إلى مسبار (السبب الحقيقي + أن الجلسة
  /// مستمرة باللمس)، أو null عندما لا يكون التحويل تلقائياً.
  String? _masbarNotice;
  String? get masbarNotice => _masbarNotice;

  MisbarQuestion? _misbarQuestion;
  MisbarQuestion? get misbarQuestion => _misbarQuestion;

  int? _selectedMisbarOptionIndex;
  int? get selectedMisbarOptionIndex => _selectedMisbarOptionIndex;

  // ---------- الإعدادات والحزمة ----------

  TasmeeSpeechMode _speechMode = TasmeeSpeechMode.auto;
  TasmeeSpeechMode get speechMode => _speechMode;

  ArabicPackStatus _packStatus = ArabicPackStatus.unknown;
  ArabicPackStatus get packStatus => _packStatus;

  bool _packChecking = false;
  bool get packChecking => _packChecking;

  bool? _onDeviceArabicAvailable;
  bool? get onDeviceArabicAvailable => _onDeviceArabicAvailable;

  /// true عندما تعرض الشاشة بوابة تنزيل الحزمة بدل إعدادات التسميع.
  bool _showPackGate = false;
  bool get showPackGate => _showPackGate;

  // ---------- حالة داخلية ----------

  String _lastFinalChunk = '';
  bool _sessionStartsWithBasmala = false;
  String _surahName = '';
  int _surahNumber = 1;
  QuranData? _quranData;
  bool _disposed = false;

  // لإعادة الجلسة بنفس النطاق من شاشة الملخص.
  List<Ayah>? _lastAyahs;
  String? _lastSurahName;
  int? _lastSurahNumber;
  bool _lastStartsWithBasmala = false;
  QuranData? _lastQuranData;

  // ---------- الإعدادات والحزمة ----------

  /// يقرأ وضع التعرف المحفوظ ويفحص حالة الحزمة العربية.
  /// يُستدعى عند فتح الشاشة.
  Future<void> initialize() async {
    _speechMode = await TasmeeSpeech.loadMode();
    notifyListeners();
    await refreshPackStatus();
  }

  Future<void> changeMode(TasmeeSpeechMode mode) async {
    await TasmeeSpeech.saveMode(mode);
    _speechMode = mode;
    notifyListeners();
  }

  /// يحدّث حالة حزمة العربية لعرضها في بطاقة الإعدادات.
  /// يعيد true إن كانت العربية مدعومة.
  Future<bool> refreshPackStatus() async {
    if (_packChecking) {
      return _packStatus == ArabicPackStatus.installed;
    }
    _packChecking = true;
    _packStatus = ArabicPackStatus.checking;
    notifyListeners();
    try {
      final initFailure = await _listener.ensureInitialized();
      if (initFailure != null) {
        _packStatus = ArabicPackStatus.unsupported;
        _onDeviceArabicAvailable = false;
        return false;
      }
      final locales = await _listener.availableLocales();
      final hasArabic = locales.any((l) => l.localeId.startsWith('ar'));
      _onDeviceArabicAvailable = hasArabic;
      _packStatus = ArabicSpeechPack.instance.statusFrom(
        speechAvailable: true,
        hasArabic: hasArabic,
      );
      return hasArabic;
    } finally {
      _packChecking = false;
      notifyListeners();
    }
  }

  /// يفتح صفحة تنزيل الحزمة العربية الرسمية في إعدادات النظام.
  /// يعيد true إن فُتحت الصفحة.
  Future<bool> openPackDownload() =>
      ArabicSpeechPack.instance.openDownloadSettings();

  /// يخفي بوابة الحزمة (بعد تنزيلها وإعادة الفحص مثلاً).
  void hidePackGate() {
    _showPackGate = false;
    notifyListeners();
  }

  // ---------- بدء الجلسة وإنهاؤها ----------

  /// يبدأ جلسة تسميع على [ayahs]. إن تعذّر الصوت تُعرض حالة
  /// الخطأ مع السبب — ولا تبدأ أي جلسة صوتية فاشلة بصمت.
  Future<void> startSession({
    required List<Ayah> ayahs,
    required QuranData quranData,
    required int surahNumber,
    required String surahName,
    required bool startsWithBasmala,
  }) async {
    if (ayahs.isEmpty) return;
    _lastAyahs = ayahs;
    _lastQuranData = quranData;
    _lastSurahNumber = surahNumber;
    _lastSurahName = surahName;
    _lastStartsWithBasmala = startsWithBasmala;

    _ayahs = ayahs;
    _quranData = quranData;
    _surahNumber = surahNumber;
    _surahName = surahName;
    _sessionStartsWithBasmala = startsWithBasmala;
    _tokens = RecitationEngine.buildTokens(ayahs);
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
    _uncertainBanner = null;
    _lastFinalChunk = '';
    _liveTranscript = '';
    _liveMatchedCount = 0;
    _liveComplete = true;
    _liveWordFirstSeenAt.clear();
    _errorMessage = null;
    _listeningOnDevice = null;
    _recorderStoppedForSpeech = false;
    _sessionAudioPath = null;
    _audioRecordingActive = false;
    _useMisbar = false;
    _masbarAuto = false;
    _masbarNotice = null;
    _misbarQuestion = null;
    _selectedMisbarOptionIndex = null;
    _showPackGate = false;
    _micSilent = false;
    _phase = TasmeeSessionPhase.active;
    _voiceEnabled = true;
    notifyListeners();

    await _startVoice();
  }

  /// يعيد الجلسة بنفس النطاق (من شاشة الملخص).
  Future<void> restartSession() async {
    final ayahs = _lastAyahs;
    final data = _lastQuranData;
    if (ayahs == null || data == null) return;
    await startSession(
      ayahs: ayahs,
      quranData: data,
      surahNumber: _lastSurahNumber ?? 1,
      surahName: _lastSurahName ?? '',
      startsWithBasmala: _lastStartsWithBasmala,
    );
  }

  /// يوقف الجلسة ويعود إلى الإعدادات.
  Future<void> stopSession() async {
    _voiceEnabled = false;
    await _listener.stop();
    await _stopRecorder();
    _stopSilenceTimer();
    _phase = TasmeeSessionPhase.setup;
    notifyListeners();
  }

  void _finishSession() {
    _voiceEnabled = false;
    unawaited(_listener.stop());
    unawaited(_stopRecorder());
    _stopSilenceTimer();
    _phase = TasmeeSessionPhase.finished;
    notifyListeners();
  }

  // ---------- مسار الصوت ----------

  /// يجهّز الصوت ويبدأ الاستماع — دون إنترنت أولاً، ثم مسبار
  /// فوراً عند أي تعذّر، دون أي محاولة أونلاين تلقائية:
  ///
  /// 1) الفحص الأولي للاستماع المحلي: تهيئة + لغة عربية
  ///    ([TasmeeListener.checkOnDeviceSupport]). إن تعذّر
  ///    ينتقل التسميع فوراً إلى نمط مسبار ([_switchToMasbarAutomatically])
  ///    دون طلب إنترنت ودون بوابة حزمة تحجب الجلسة.
  /// 2) بدء الاستماع دون نت (`onDevice: true`، ‏ar-SA) —
  ///    وهو ما يحوّله أندرويد إلى
  ///    `RecognizerIntent.EXTRA_PREFER_OFFLINE` — إلا إن
  ///    اختار المستخدم «أونلاين» صراحةً في الإعدادات، فيبدأ
  ///    أونلاين. إن نجح يُحفظ الوضع المستخدم ويُسجَّل الصوت.
  /// 3) إن فشل بدء الاستماع دون نت لأي سبب (حزمة مفقودة،
  ///    لغة غير مدعومة، مهلة، رفض بدء، إذن، ميكروفون مشغول)
  ///    ينتقل التسميع فوراً إلى نمط مسبار دون توقف — لا
  ///    محاولة أونلاين تلقائية قبل مسبار، ولا رسالة مهلة
  ///    عامة، ولا شاشة خطأ. الأونلاين خيار لاحق صريح فقط
  ///    من داخل مسبار عبر [tryOnlineVoice].
  Future<void> _startVoice() async {
    if (_phase != TasmeeSessionPhase.active || !_voiceEnabled) return;
    _errorMessage = null;
    _masbarNotice = null;

    // 1) الفحص الأولي للاستماع المحلي.
    final offlineCheck = await _listener.checkOnDeviceSupport();
    if (offlineCheck != null) {
      _switchToMasbarAutomatically(offlineCheck);
      return;
    }
    if (_phase != TasmeeSessionPhase.active || !_voiceEnabled) return;

    // 2) اللغة العربية من المتاح على الجهاز (ar-SA أولاً).
    final locales = await _listener.availableLocales();
    final localeId = TasmeeSpeech.pickArabicLocale(
      locales.map((l) => l.localeId),
    );
    if (localeId == null) {
      // لا عربية أصلاً: مسبار فوراً، لا بوابة حزمة تحجب الجلسة.
      _switchToMasbarAutomatically(TasmeeStartFailure.noArabicLocale);
      return;
    }
    _onDeviceArabicAvailable = true;
    _packStatus = ArabicSpeechPack.instance.statusFrom(
      speechAvailable: true,
      hasArabic: true,
    );
    if (_phase != TasmeeSessionPhase.active || !_voiceEnabled) return;

    // 3) بدء الاستماع — دون نت أولاً دائماً إلا في وضع
    // «أونلاين» الصريح الذي اختاره المستخدم بنفسه.
    final preferOnline = _speechMode == TasmeeSpeechMode.onlineOnly;
    final onDevice = !preferOnline;
    final failure = await _listener.startListening(
      localeId: localeId,
      onDevice: onDevice,
    );
    if (failure != null) {
      _switchToMasbarAutomatically(failure);
      return;
    }
    // نجاح الصوت: اخرج من مسبار إن كنا فيه (إعادة محاولة).
    _useMisbar = false;
    _masbarAuto = false;
    _masbarNotice = null;
    _misbarQuestion = null;
    _selectedMisbarOptionIndex = null;
    _listeningOnDevice = onDevice;
    _lastVoiceFailure = null;
    _errorMessage = null;
    notifyListeners();

    // 4) التسجيل الصوتي — بعد تأكيد الاستماع فقط، لا قبله أبداً.
    //    ملف m4a محلي واحد للجلسة؛ كل خطأ يُسجَّل في «أخطائي»
    //    مرتبطاً بهذا المسار، فيسمع المستخدم قراءته عند موضع
    //    الخطأ. في نمط مسبار (بلا ميكروفون) تُسجَّل الأخطاء
    //    نصاً فقط دون مقطع صوتي.
    await _startRecorderIfPossible();
    _startSilenceTimer();
  }

  Future<void> _startRecorderIfPossible() async {
    if (_phase != TasmeeSessionPhase.active) return;
    try {
      final path =
          await _startRecording(surahNumber: _surahNumber);
      if (!_disposed && _phase == TasmeeSessionPhase.active) {
        _sessionAudioPath = path;
        _audioRecordingActive = path != null;
        notifyListeners();
      }
    } catch (_) {
      _audioRecordingActive = false;
    }
  }

  Future<void> _stopRecorder() async {
    if (!_audioRecordingActive && _sessionAudioPath == null) return;
    try {
      final path = await _stopRecording();
      if (path != null) _sessionAudioPath = path;
    } catch (_) {}
    _audioRecordingActive = false;
  }

  /// إعادة المحاولة من بطاقة الخطأ داخل الجلسة.
  /// من داخل مسبار: يعيد محاولة الصوت دون نت أولاً، فإن نجح
  /// خرجت الجلسة من مسبار إلى الصوت، وإن تعذّر بقيت في مسبار.
  Future<void> retryVoice() async {
    if (_phase != TasmeeSessionPhase.active) return;
    _voiceEnabled = true;
    _errorMessage = null;
    notifyListeners();
    await _startVoice();
  }

  /// إيقاف/تشغيل الصوت يدوياً من شريط التحكم داخل الجلسة.
  Future<void> toggleVoice() async {
    if (_phase != TasmeeSessionPhase.active) return;
    if (_voiceEnabled) {
      _voiceEnabled = false;
      _stopSilenceTimer();
      await _listener.stop();
      notifyListeners();
      return;
    }
    _voiceEnabled = true;
    _errorMessage = null;
    notifyListeners();
    await _startVoice();
  }

  // ---------- معالجة نتائج الاستماع ----------

  void _onListenerState(TasmeeListenerState state) {
    if (_disposed) return;
    // تجاهل أحداث حالة قديمة وصلت متأخرة: أحداث البث تصل
    // بشكل غير متزامن، فقد يصل حدث خطأ من محاولة بدء سابقة
    // أثناء إعادة محاولة جديدة (بعد أن أصبحت حالة المستمع
    // starting أو listening) فيحوّل الجلسة إلى مسبار خطأً
    // ويقتل المحاولة الجديدة قبل بدئها. إن لم تكن حالة
    // المستمع الحالية هي حالة الحدث نفسه فالحدث عالق ويُتجاهل.
    if (state != _listener.state) return;
    _listeningState = state;
    if (state == TasmeeListenerState.listening) {
      _errorMessage = null;
      _startSilenceTimer();
    }
    if (state == TasmeeListenerState.error &&
        _phase == TasmeeSessionPhase.active &&
        _voiceEnabled) {
      // فشل متكرر بعد إعادة تشغيل: إن كان التسجيل يعمل ولم
      // نوقفه بعد لهذا السبب، أوقفه وأعد المحاولة دونه مرة واحدة
      // (تعارض الميكروفون هو السبب الأشهر على أجهزة سامسونغ).
      if (_audioRecordingActive && !_recorderStoppedForSpeech) {
        _recorderStoppedForSpeech = true;
        _voiceEnabled = true;
        unawaited(_stopRecorder().then((_) async {
          if (_disposed || _phase != TasmeeSessionPhase.active) return;
          _errorMessage =
              'تعارض الميكروفون مع تسجيل الجلسة — أُوقف التسجيل وسيُعاد التسميع الصوتي.';
          notifyListeners();
          await _startVoice();
        }));
        return;
      }
      // فشل الصوت أثناء الجلسة بعد كل إعادة التشغيل: لا شاشة
      // خطأ توقف الجلسة — انتقل إلى نمط مسبار التفاعلي.
      // يُعاد التحقق بعد 150ms أن الخطأ ما زال قائماً قبل
      // التحويل: أحداث الحالة تصل متأخرة، وخطأ محاولة سابقة
      // قد يصل أثناء إعادة محاولة جديدة؛ فإن طُبّق فوراً
      // أوقف المحاولة الجديدة قبل بدئها. بعد المهلة، إن بدأت
      // محاولة جديدة (الحالة starting/listening) أو أُوقف
      // الاستماع (idle) يُتجاهل الخطأ القديم.
      final failure =
          _listener.lastFailure ?? TasmeeStartFailure.listenRejected;
      Timer(const Duration(milliseconds: 150), () {
        if (_disposed ||
            _phase != TasmeeSessionPhase.active ||
            !_voiceEnabled ||
            _listener.state != TasmeeListenerState.error) {
          return;
        }
        _switchToMasbarAutomatically(failure);
      });
    }
    notifyListeners();
  }

  void _onListenResult(TasmeeListenResult result) {
    if (_disposed || _phase != TasmeeSessionPhase.active || _useMisbar) {
      return;
    }
    if (!result.isFinal) {
      // نتيجة جزئية: عرض حي + متابعة حية فقط، بلا تثبيت.
      // المحاذاة القسرية التقريبية: النتائج الجزئية (partialResults)
      // + ترتيب الكلمات — بلا توقيت حقيقي لكل كلمة (انظر
      // RecitationEngine.approximateForcedAlignment). تُسجَّل
      // لحظة أول سماع كل كلمة لتقدير مدة بقائها المنطوقة
      // (إلى أول سماع الكلمة التالية) لملاحظة التجويد الزمنية.
      _liveTranscript = result.text;
      final spoken = RecitationEngine.normalizeSpoken(result.text);
      final alignment = RecitationEngine.approximateForcedAlignment(
        tokens: _tokens,
        startIndex: _currentIndex,
        spokenWords: spoken,
      );
      _liveMatchedCount = alignment.matchedTokenIndices.length;
      _liveComplete = !alignment.lastWordPartial;
      final now = DateTime.now();
      for (final index in alignment.matchedTokenIndices) {
        _liveWordFirstSeenAt.putIfAbsent(index, () => now);
      }
      notifyListeners();
      return;
    }
    _processFinal(result.text, result.confidence);
  }

  void _processFinal(String recognizedText, double? confidence) {
    if (recognizedText.isEmpty) return;
    if (recognizedText == _lastFinalChunk) return;
    _lastFinalChunk = recognizedText;
    if (_currentIndex >= _tokens.length) return;

    var spoken = RecitationEngine.normalizeSpoken(recognizedText)
        .where((w) => w.isNotEmpty)
        .toList();
    if (spoken.isEmpty) return;

    // البسملة المنطوقة في بداية سورة ليست من الآية 1.
    if (_currentIndex == 0 && _sessionStartsWithBasmala) {
      spoken = stripLeadingBasmalaWords(spoken);
      if (spoken.isEmpty) return;
    }

    // مطابقة القرآن كلمة بكلمة (Quran Text Matching): كل كلمة
    // منطوقة تُمرَّر عبر matchNextWord — تطابق فتتقدم المؤشر
    // (currentWordIndex + 1)، ومتخطاة أو مبدّلة فتُسجَّل مع
    // مسافة ليفنشتاين التشخيصية في النتيجة.
    final stepResults = <RecitationWordResult>[];
    var cursor = _currentIndex;
    var extraSpoken = 0;
    for (var i = 0; i < spoken.length; i++) {
      if (cursor >= _tokens.length) {
        extraSpoken = spoken.length - i;
        break;
      }
      final step = RecitationEngine.matchNextWord(
        tokens: _tokens,
        currentWordIndex: cursor,
        spokenWords: [spoken[i]],
      );
      stepResults.addAll(step.results);
      cursor = step.nextIndex;
    }
    if (stepResults.isEmpty && extraSpoken == 0) {
      return;
    }

    var nextIndex = cursor;
    var correct = 0;
    var skipped = 0;
    var substituted = 0;
    String? alert;
    String? tajweedNote;
    int? firstUncertainPosition;

    for (var i = 0; i < stepResults.length; i++) {
      final result = stepResults[i];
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
        // ملاحظة التجويد الزمنية التقديرية: مدة الكلمة ≈ من
        // أول سماعها في نتيجة جزئية إلى أول سماع الكلمة
        // التالية؛ إن لم تُسمع الكلمة التالية بعد فلا ملاحظة.
        // تُدمج مع الملاحظة النصية وتُسجَّل مع الخطأ.
        final effectiveResult = _withTimingNote(result, tokenPosition);
        _mistakeIndices.add(tokenPosition);
        _sessionMistakes.add(effectiveResult);
        if (effectiveResult.isSkipped) {
          skipped++;
        } else if (effectiveResult.isSubstituted) {
          substituted++;
          alert =
              'قيل "${effectiveResult.spokenWord ?? ''}" والصواب "${effectiveResult.token.rawWord}"';
          tajweedNote = effectiveResult.tajweedNote;
        }
        unawaited(_logMistake(effectiveResult));
      }
    }

    if (firstUncertainPosition != null) {
      nextIndex = _currentIndex + firstUncertainPosition;
    }

    _currentIndex = nextIndex;
    _liveWordFirstSeenAt.removeWhere((index, _) => index < _currentIndex);
    _correctCount += correct;
    _skippedCount += skipped;
    _substitutedCount += substituted;
    _hintedIndex = null;
    _liveTranscript = '';
    _liveMatchedCount = 0;
    _liveComplete = true;
    _uncertainBanner = firstUncertainPosition != null
        ? 'الكلمة غير مؤكدة (ثقة التعرف منخفضة) — أعد قراءتها بصوت أوضح.'
        : null;
    if (alert != null) {
      _activeAlert = alert;
      _activeTajweedNote = tajweedNote;
      _onErrorAlert?.call();
      _alertTimer?.cancel();
      _alertTimer = Timer(const Duration(seconds: 5), () {
        if (!_disposed) {
          _activeAlert = null;
          _activeTajweedNote = null;
          notifyListeners();
        }
      });
    } else if (stepResults.isNotEmpty) {
      _activeAlert = null;
      _activeTajweedNote = null;
    }
    notifyListeners();

    if (nextIndex >= _tokens.length && _tokens.isNotEmpty) {
      _finishSession();
    }
  }

  /// يدمج ملاحظة التجويد الزمنية التقديرية (طول المد/الغنة)
  /// مع الملاحظة النصية لنتيجة خطأ واحدة. المدة ≈ من أول
  /// سماع الكلمة في نتيجة جزئية إلى أول سماع الكلمة التالية؛
  /// إن لم تُسمع الكلمة التالية بعد (أو لم تُسمع الكلمة
  /// أصلاً في نتيجة جزئية) فلا ملاحظة زمنية وتُعاد النتيجة
  /// كما هي. تقدير من توقيت النتائج الجزئية فقط، لا توقيت
  /// صوتي دقيق — انظر RecitationEngine.tajweedTimingNote.
  RecitationWordResult _withTimingNote(
    RecitationWordResult result,
    int tokenPosition,
  ) {
    final startedAt = _liveWordFirstSeenAt[tokenPosition];
    final nextStartedAt = _liveWordFirstSeenAt[tokenPosition + 1];
    if (startedAt == null || nextStartedAt == null) return result;
    final timingNote = RecitationEngine.tajweedTimingNote(
      rawWord: result.token.rawWord,
      hold: nextStartedAt.difference(startedAt),
    );
    if (timingNote == null) return result;
    final textNote = result.tajweedNote;
    return result.copyWith(
      tajweedNote: textNote == null || textNote.isEmpty
          ? timingNote
          : '$textNote — $timingNote',
    );
  }

  Future<void> _logMistake(RecitationWordResult result) async {
    final onMistake = _onMistake;
    if (onMistake == null) return;
    try {
      await onMistake(
        result: result,
        audioPath: _sessionAudioPath ?? '',
        surahName: _surahName,
      );
    } catch (_) {}
  }

  // ---------- صمت الميكروفون ----------

  void _startSilenceTimer() {
    _stopSilenceTimer();
    _silenceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      final last = _listener.lastAudibleAt;
      final silent = _listeningState == TasmeeListenerState.listening &&
          (last == null ||
              DateTime.now().difference(last).inSeconds >= 5);
      if (silent != _micSilent) {
        _micSilent = silent;
        notifyListeners();
      }
    });
  }

  void _stopSilenceTimer() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _micSilent = false;
  }

  // ---------- الكشف اليدوي والتلميح ----------

  /// يكشف الكلمة الحالية يدوياً (دون احتسابها صحيحة) ويتقدم.
  /// في نمط مسبار يحمّل سؤال الكلمة التالية مباشرة، فيبقى
  /// التقدم اليدوي باللمس متسقاً مع أسئلة مسبار.
  void revealCurrent() {
    if (_phase != TasmeeSessionPhase.active) return;
    if (_currentIndex >= _tokens.length) return;
    _manualRevealed.add(_currentIndex);
    _currentIndex++;
    _hintedIndex = null;
    _uncertainBanner = null;
    notifyListeners();
    if (_currentIndex >= _tokens.length) {
      _finishSession();
      return;
    }
    if (_useMisbar) _loadNextMisbarQuestion();
  }

  /// يعيد نص تلميح الكلمة الحالية (حرفها الأول)، أو null.
  String? hintCurrent() {
    if (_phase != TasmeeSessionPhase.active) return null;
    if (_currentIndex >= _tokens.length) return null;
    final target = _tokens[_currentIndex];
    _hintedIndex = _currentIndex;
    notifyListeners();
    return 'تلميح للكلمة القادمة في الآية (${target.ayahNumber}): '
        'تبدأ بحرف "${target.rawWord.isNotEmpty ? target.rawWord[0] : ''}"';
  }

  /// من لافتة «غير مؤكدة»: أخفِ اللافتة وتخطَّ الكلمة يدوياً.
  void dismissUncertainAndSkip() {
    _uncertainBanner = null;
    revealCurrent();
  }

  // ---------- نمط مسبار (تلقائي عند تعذّر دون نت، أو صريح) ----------

  /// يتحول إلى نمط مسبار — إما باختيار المستخدم الصريح، أو
  /// تلقائياً عند تعذّر الصوت دون نت ([automatic] = true مع
  /// إشعار يسمّي السبب). في الحالتين الجلسة مستمرة من نفس
  /// الموضع، والتقدم باللمس: اختيار الكلمة التالية من الخيارات،
  /// أو «كشف» الكلمة الحالية والتقدم يدوياً، أو «تلميح».
  void switchToMisbar({
    bool automatic = false,
    TasmeeStartFailure? failure,
    String? notice,
  }) {
    if (_phase != TasmeeSessionPhase.active) return;
    _voiceEnabled = false;
    unawaited(_listener.stop());
    _stopSilenceTimer();
    _useMisbar = true;
    _masbarAuto = automatic;
    _masbarNotice = notice ??
        (automatic && failure != null
            ? TasmeeSpeech.masbarNoticeFor(failure)
            : null);
    if (failure != null) _lastVoiceFailure = failure;
    _errorMessage = null;
    _loadNextMisbarQuestion();
    notifyListeners();
  }

  /// التحويل الفوري إلى مسبار عند تعذّر الصوت دون نت — دون
  /// توقف، دون طلب إنترنت، دون بوابة حزمة، دون رسالة مهلة
  /// عامة. هذا هو مسار الرجوع الوحيد في التسميع؛ الأونلاين
  /// لا يُجرَّب هنا أبداً، بل لاحقاً فقط عبر [tryOnlineVoice].
  void _switchToMasbarAutomatically(TasmeeStartFailure failure) {
    switchToMisbar(automatic: true, failure: failure);
  }

  /// خيار لاحق صريح فقط (لا يُستدعى تلقائياً أبداً): من داخل
  /// نمط مسبار، يجرّب الصوت أونلاين مرة واحدة. عند نجاحه يعود
  /// التسميع الصوتي (أونلاين) ويخرج من مسبار؛ وعند فشله تبقى
  /// الجلسة في مسبار دون توقف، مع رسالة الفشل المزدوج التي
  /// تسمّي الحلين (تنزيل الحزمة أو التحقق من الإنترنت).
  /// يعيد true عند نجاح العودة إلى الصوت.
  Future<bool> tryOnlineVoice() async {
    if (_phase != TasmeeSessionPhase.active || !_useMisbar) return false;
    if (!await TasmeeSpeech.hasInternet()) {
      _lastVoiceFailure = TasmeeStartFailure.noInternet;
      _errorMessage = TasmeeStartFailure.noInternet.message;
      notifyListeners();
      return false;
    }
    final locales = await _listener.availableLocales();
    // خدمة Google الأونلاين قد تدعم العربية حتى دون ظهورها
    // في قائمة لغات الجهاز، فتُجرَّب بـ ar-SA عند غيابها.
    final localeId = TasmeeSpeech.pickArabicLocale(
          locales.map((l) => l.localeId),
        ) ??
        'ar-SA';
    _voiceEnabled = true;
    _errorMessage = null;
    notifyListeners();
    final failure = await _listener.startListening(
      localeId: localeId,
      onDevice: false,
    );
    if (failure != null) {
      _voiceEnabled = false;
      _lastVoiceFailure = TasmeeStartFailure.dualModeFailed;
      _errorMessage = TasmeeStartFailure.dualModeFailed.message;
      notifyListeners();
      return false;
    }
    _useMisbar = false;
    _masbarAuto = false;
    _masbarNotice = null;
    _misbarQuestion = null;
    _selectedMisbarOptionIndex = null;
    _listeningOnDevice = false;
    _lastVoiceFailure = null;
    _errorMessage = null;
    notifyListeners();
    await _startRecorderIfPossible();
    _startSilenceTimer();
    return true;
  }

  void _loadNextMisbarQuestion() {
    final data = _quranData;
    if (data == null || _currentIndex >= _tokens.length) {
      _misbarQuestion = null;
      notifyListeners();
      return;
    }
    final currentToken = _tokens[_currentIndex];
    final surah = data.surah(currentToken.surahNumber);
    final revealedKeys = <String>{
      for (var i = 0; i < _currentIndex; i++) _tokens[i].key,
    };
    _misbarQuestion = MisbarRecitationService.instance.getNextQuestion(
      pageAyahs: _ayahs,
      surah: surah,
      revealedWordKeys: revealedKeys,
      quranData: data,
    );
    _selectedMisbarOptionIndex = null;
    notifyListeners();
  }

  Future<void> answerMisbar(int index) async {
    final question = _misbarQuestion;
    if (question == null || _selectedMisbarOptionIndex != null) return;
    final option = question.options[index];
    final isCorrect = await MisbarRecitationService.instance.submitAnswer(
      question: question,
      selectedOption: option,
    );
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
        _onErrorAlert?.call();
      }
    }
    notifyListeners();
    if (_currentIndex >= _tokens.length && _tokens.isNotEmpty) {
      _finishSession();
      return;
    }
    await Future.delayed(const Duration(milliseconds: 600));
    if (!_disposed && _useMisbar && _phase == TasmeeSessionPhase.active) {
      _loadNextMisbarQuestion();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _alertTimer?.cancel();
    _stopSilenceTimer();
    super.dispose();
  }
}
