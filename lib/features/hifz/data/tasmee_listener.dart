import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'tasmee_speech.dart';

/// لغة تعرف صوتي واحدة (عرض مبسّط من `LocaleName`).
class TasmeeLocale {
  const TasmeeLocale(this.localeId);
  final String localeId;
}

/// نمط الاستماع: إملاء (تلاوة متصلة طويلة) أو تأكيد (عبارات قصيرة).
enum TasmeeListenMode { dictation, confirmation }

/// واجهة التعرف الصوتي المجردة — يغلّفها [SpeechToTextRecognizer]
/// بمكتبة speech_to_text، ويستبدلها الاختبار بمحاكاة دون جهاز.
/// تجريدها هو ما يجعل مسار بدء الاستماع قابلاً للاختبار أصلاً.
abstract class SpeechRecognizer {
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  });

  Future<List<TasmeeLocale>> locales();

  /// يبدأ الاستماع. يُكمل المستقبل فور قبول المنصة لبدء الاستماع
  /// (لا عند انتهاء الجلسة)؛ وصول حالة `listening` هو الدليل
  /// الوحيد على أن الاستماع يعمل فعلاً — انظر [TasmeeListener].
  Future<void> listen({
    required void Function(String text, double? confidence, bool isFinal)
        onResult,
    void Function(double level)? onSoundLevel,
    required String localeId,
    required bool onDevice,
    required TasmeeListenMode listenMode,
    required Duration pauseFor,
    required Duration listenFor,
  });

  /// يعيد ربط هذا المستمع بقناة المنصة المشتركة قبل بدء الاستماع:
  /// ينشئ مثيل تعرف جديداً ويهيّئه بهذه المعالجات، لأن مكتبة
  /// speech_to_text تشارك قناة منصة واحدة بين كل مثيلاتها في
  /// التطبيق، وآخر مثيل هيّأها يسرق معالجات الحالة — فيبدأ
  /// الاستماع من شاشة أخرى ولا تصلها حالة `listening` أبداً
  /// فتنتهي مهلة 8 ثوانٍ دون سبب حقيقي. يعيد true عند نجاح
  /// إعادة الربط. يُستدعى عند كل بدء استماع، لا عند التهيئة
  /// الأولى فقط.
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  });

  Future<void> stop();

  Future<void> cancel();

  bool get isListening;
}

/// محوّل speech_to_text إلى [SpeechRecognizer].
class SpeechToTextRecognizer implements SpeechRecognizer {
  SpeechToTextRecognizer([stt.SpeechToText? speech])
      : _speech = speech ?? stt.SpeechToText();

  stt.SpeechToText _speech;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) {
    return _speech.initialize(
      onStatus: onStatus,
      onError: onError,
      debugLogging: false,
    );
  }

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    // مثيل جديد: استدعاء initialize عليه يعيد تعيين معالجات
    // قناة المنصة المشتركة إلى هذا المستمع. إعادة التهيئة على
    // المنصة آمنة ومتكررة (تتحقق من الإذن فقط وتعيد النجاح).
    _speech = stt.SpeechToText();
    try {
      final ok = await _speech.initialize(
        onStatus: onStatus,
        onError: onError,
        debugLogging: false,
      );
      if (!ok) return false;
      // ألغِ أي جلسة منصة عالقة من مثيل سابق: علامة الاستماع
      // الأصلية تبقى مرفوعة إن انتهت جلسة سابقة دون إيقاف،
      // وعندها يرفض بدء الاستماع التالي فوراً بلا حالة ولا خطأ.
      try {
        await _speech.cancel();
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<TasmeeLocale>> locales() async {
    final result = await _speech.locales();
    return result.map((l) => TasmeeLocale(l.localeId)).toList();
  }

  /// التعرف على الكلام العربي (ASR) — التقنية 1 من خط التسميع:
  /// يبدأ الاستماع بلغة `ar-SA`، و`onDevice: true` يفرض
  /// التعرف المحلي على الجهاز: مكتبة speech_to_text 7.4.0
  /// (Android) تمرّرها إلى `RecognizerIntent.EXTRA_PREFER_OFFLINE`
  /// فيقتدي محرك أندرويد بحزمة العربية دون نت عندما تكون
  /// مثبتة؛ وإن غابت الحزمة يفشل البدء فيتحول التطبيق
  /// فوراً إلى نمط مسبار التفاعلي المحلي دون طلب إنترنت
  /// (انظر TasmeeSessionController). `partialResults: true`
  /// يبث النتائج الجزئية أثناء النطق — وهي أساس المحاذاة
  /// القسرية التقريبية وقياس مدة كل كلمة تقديرياً.
  @override
  Future<void> listen({
    required void Function(String text, double? confidence, bool isFinal)
        onResult,
    void Function(double level)? onSoundLevel,
    required String localeId,
    required bool onDevice,
    required TasmeeListenMode listenMode,
    required Duration pauseFor,
    required Duration listenFor,
  }) async {
    await _speech.listen(
      onResult: (result) {
        double? confidence;
        try {
          if (result.alternates.isNotEmpty) {
            confidence = result.alternates.first.confidence;
          }
        } catch (_) {
          confidence = null;
        }
        onResult(result.recognizedWords, confidence, result.finalResult);
      },
      onSoundLevelChange: onSoundLevel,
      listenOptions: stt.SpeechListenOptions(
        listenFor: listenFor,
        pauseFor: pauseFor,
        localeId: localeId,
        listenMode: listenMode == TasmeeListenMode.dictation
            ? stt.ListenMode.dictation
            : stt.ListenMode.confirmation,
        cancelOnError: false,
        partialResults: true,
        autoPunctuation: false,
        onDevice: onDevice,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();

  @override
  bool get isListening => _speech.isListening;
}

/// حالة المستمع — تُبث للواجهة فلا يبقى أي زر عالقاً بلا حالة.
enum TasmeeListenerState {
  /// خامل: لا استماع ولا محاولة بدء.
  idle,

  /// جارٍ بدء الاستماع (إذن/تهيئة/انتظار حالة listening).
  starting,

  /// يستمع فعلاً (وصلت حالة listening).
  listening,

  /// توقف الاستماع مؤقتاً وسيُعاد تلقائياً (استمرارية الجلسة).
  restarting,

  /// توقف بعد فشل متكرر — يتطلب «أعد المحاولة» صراحةً.
  error,
}

/// نتيجة تعرف واحدة: نص منطوق مع ثقته وما إن كانت نهائية.
class TasmeeListenResult {
  const TasmeeListenResult({
    required this.text,
    this.confidence,
    required this.isFinal,
  });

  final String text;
  final double? confidence;
  final bool isFinal;
}

/// آلة حالات الاستماع الصوتي المستمر — قلب التسميع الجديد.
///
/// القواعد التي تقتل الفشل الصامت القديم:
/// 1. إذن الميكروفون يُطلب صراحةً أولاً، ورفضه فشل معلَن
///    برسالة وإجراء، لا تحويل صامت إلى نمط آخر.
/// 2. `listen()` لا تُنتظر بمهلة تلغي الجلسة: تُستدعى دون
///    انتظار، ويُثبت البدء بوصول حالة `listening` أو بفحص
///    `isListening` خلال مهلة 8 ثوانٍ. إن لم تصل الحالة يُلغى
///    البدء ويُبلَّغ السبب.
/// 3. توقف الاستماع (صمت/انتهاء/خطأ) يُعاد تلقائياً ما دامت
///    الجلسة نشطة، بلا حد لعدد مرات الفشل: الاستماع يستمر
///    حتى يوقفه المستخدم بنفسه (زر الإيقاف) — طلب صريح
///    2026-12-12. فشل البدء الأول وحده يُبلَّغ للمتصل
///    (فيحوّل الجلسة إلى مسبار)؛ أما بعد بدء ناجح فلا
///    إيقاف تلقائي أبداً، بل إعادة تشغيل بتراجع تدريجي
///    وحارس دوري يلتقط موت الاستماع الصامت.
/// 4. مستوى الصوت يُبث حياً: الواجهة تعرض عدّاد ميكروفون،
///    فيرى المستخدم فوراً أن الميكروفون يلتقط صوته.
class TasmeeListener {
  TasmeeListener({
    required SpeechRecognizer recognizer,
    Future<PermissionStatus> Function()? requestMicrophonePermission,
    this.continuous = true,
  })  : _recognizer = recognizer,
        _requestMicrophonePermission = requestMicrophonePermission ??
            (() => Permission.microphone.request());

  final SpeechRecognizer _recognizer;
  final Future<PermissionStatus> Function() _requestMicrophonePermission;

  /// هل يعيد الاستماع تلقائياً عند توقفه (جلسة تسميع) أم لمرة
  /// واحدة فقط (بحث صوتي)؟
  final bool continuous;

  /// عدد مرات الفشل المتتالي قبل إيقاف إعادة التشغيل في
  /// الاستماع لمرة واحدة فقط؛ الاستماع المستمر (التسميع)
  /// لا يتوقف تلقائياً أبداً حتى يوقفه المستخدم.
  static const int maxConsecutiveFailures = 3;

  final _stateController = StreamController<TasmeeListenerState>.broadcast();
  final _resultsController = StreamController<TasmeeListenResult>.broadcast();
  final _soundLevelController = StreamController<double>.broadcast();

  Stream<TasmeeListenerState> get states => _stateController.stream;
  Stream<TasmeeListenResult> get results => _resultsController.stream;
  Stream<double> get soundLevels => _soundLevelController.stream;

  TasmeeListenerState _state = TasmeeListenerState.idle;
  TasmeeListenerState get state => _state;

  /// آخر سبب فشل (إن وجد) مع رسالته العربية.
  TasmeeStartFailure? lastFailure;
  String? get lastErrorMessage => lastFailure?.message;

  /// هل الجلسة الصوتية نشطة (يجب أن يستمر الاستماع)؟
  bool get isActive => _active;

  bool get isListening => _recognizer.isListening;

  /// آخر لحظة وصل فيها مستوى صوت فوق الصفر.
  DateTime? lastAudibleAt;

  bool _active = false;
  bool _initialized = false;
  bool _initializing = false;
  int _consecutiveFailures = 0;
  Timer? _restartTimer;
  Timer? _watchdogTimer;
  bool _disposed = false;
  String? _localeId;
  bool _onDevice = true;
  TasmeeListenMode _listenMode = TasmeeListenMode.dictation;
  Duration _pauseFor = const Duration(seconds: 30);
  Duration _listenFor = const Duration(hours: 1);

  /// هل وصلت حالة `listening` ولو لحظة أثناء محاولة البدء الحالية؟
  /// المنصة ترسلها فوراً ثم قد يتبعها خطأ سريع (مثلاً غياب حزمة
  /// اللغة) فيغلق النافذة قبل أول فحص دوري (100ms) — فكان
  /// الفحص يفوتها ويحكم بمهلة 8 ثوانٍ زوراً.
  bool _sawListening = false;

  /// رمز أول خطأ منصة وصل أثناء محاولة البدء الحالية (إن وجد)،
  /// ليُصنَّف السبب الحقيقي بدل المهلة العامة.
  String? _startErrorCode;

  void _setState(TasmeeListenerState next) {
    if (_disposed) return;
    _state = next;
    _stateController.add(next);
  }

  /// يهيّئ التعرف الصوتي مرة واحدة، مع إعادة محاولة واحدة
  /// ومهلة 10 ثوانٍ لكل محاولة. يعيد null عند النجاح،
  /// وسبب الفشل عند الفشل.
  Future<TasmeeStartFailure?> ensureInitialized() async {
    if (_initialized) return null;
    if (_initializing) {
      var waited = 0;
      while (_initializing && waited < 100) {
        await Future.delayed(const Duration(milliseconds: 100));
        waited++;
      }
      return _initialized ? null : TasmeeStartFailure.initFailed;
    }
    _initializing = true;
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final available = await TasmeeSpeech.withTimeout<bool>(
            _recognizer.initialize(
              onStatus: _onStatus,
              onError: _onError,
            ),
            TasmeeSpeech.initTimeout,
            () => false,
          );
          if (available) {
            _initialized = true;
            return null;
          }
        } catch (_) {
          // فشل سريع: يُعاد مرة واحدة أدناه.
        }
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      return TasmeeStartFailure.initFailed;
    } finally {
      _initializing = false;
    }
  }

  /// لغات التعرف المتاحة على الجهاز، بمهلة 5 ثوانٍ.
  Future<List<TasmeeLocale>> availableLocales() async {
    try {
      return await TasmeeSpeech.withTimeout<List<TasmeeLocale>>(
        _recognizer.locales(),
        TasmeeSpeech.localesTimeout,
        () => const <TasmeeLocale>[],
      );
    } catch (_) {
      return const <TasmeeLocale>[];
    }
  }

  /// الفحص الأولي للاستماع المحلي (الخطوة 1 من تصميم التسميع
  /// الأوفلاين): هل يمكن تهيئة التعرف المحلي (onDevice) مع
  /// لغة عربية على هذا الجهاز؟ يعيد null عند الإمكان، وسبب
  /// الفشل عند تعذّرها (تهيئة فاشلة أو لا عربية في اللغات).
  ///
  /// قيد معروف وصريح: `initialize()` نفسها لا تستقبل خيار
  /// onDevice — الخيار يُمرَّر في `listen()` فقط، وتحوّله
  /// إضافة speech_to_text على أندرويد إلى
  /// `RecognizerIntent.EXTRA_PREFER_OFFLINE` مع لغة ar-SA.
  /// فهذا الفحص يثبت التهيئة واللغة، والدليل النهائي على
  /// الحزمة دون نت هو نجاح `startListening(onDevice: true)`
  /// نفسها؛ فإن فشلت يحوّل المتصل الجلسة فوراً إلى مسبار.
  Future<TasmeeStartFailure?> checkOnDeviceSupport() async {
    final initFailure = await ensureInitialized();
    if (initFailure != null) return initFailure;
    final locales = await availableLocales();
    final arabic = TasmeeSpeech.pickArabicLocale(
      locales.map((l) => l.localeId),
    );
    if (arabic == null) return TasmeeStartFailure.noArabicLocale;
    return null;
  }

  /// يبدأ الاستماع المستمر. يعيد null عند بدء الاستماع فعلاً
  /// (وصلت حالة listening)، وسبب الفشل عند تعذّره.
  ///
  /// لا تُحوَّل أي حالة فشل هنا إلى نمط آخر: المتصل يقرر
  /// (إعادة المحاولة، الرجوع الأونلاين مرة، نمط مسبار صريح
  /// أو تلقائي فوري عند فشل دون نت — انظر جلسة التسميع).
  Future<TasmeeStartFailure?> startListening({
    required String localeId,
    required bool onDevice,
    TasmeeListenMode listenMode = TasmeeListenMode.dictation,
    // مهلة صمت طويلة: لا ينتهي الاستماع عند وقفة قصيرة بين
    // الآيات؛ وحتى إن انتهى من المنصة يُعاد فوراً تلقائياً.
    Duration pauseFor = const Duration(seconds: 30),
    Duration listenFor = const Duration(hours: 1),
  }) async {
    if (_disposed) return TasmeeStartFailure.listenRejected;
    if (_active && _recognizer.isListening) return null;
    _localeId = localeId;
    _onDevice = onDevice;
    _listenMode = listenMode;
    _pauseFor = pauseFor;
    _listenFor = listenFor;
    _active = true;
    _consecutiveFailures = 0;
    lastFailure = null;
    _setState(TasmeeListenerState.starting);

    // 1) إذن الميكروفون صراحةً — speech_to_text لا يطلبه بنفسه.
    try {
      final status = await _requestMicrophonePermission();
      if (status.isDenied ||
          status.isPermanentlyDenied ||
          status.isRestricted) {
        return _fail(TasmeeStartFailure.permissionDenied);
      }
    } catch (_) {
      return _fail(TasmeeStartFailure.permissionDenied);
    }

    // 2) التهيئة.
    final initFailure = await ensureInitialized();
    if (initFailure != null) return _fail(initFailure);

    // 2ب) إعادة الربط بقناة المنصة قبل كل بدء: مثيلات التعرف
    // في التطبيق (صفحة المصحف، شاشة التسميع، الاختبار، البحث
    // الصوتي) تشارك قناة منصة واحدة، وآخر من هيّأها يسرق
    // معالجات الحالة. بدون إعادة الربط قد يبدأ الاستماع فعلياً
    // ولا تصل حالة listening إلى هذا المستمع أبداً، فتنتهي
    // مهلة 8 ثوانٍ دون سبب حقيقي. فشل إعادة الربط لا يمنع
    // المحاولة بالمسار القديم.
    try {
      await _recognizer.rebind(onStatus: _onStatus, onError: _onError);
    } catch (_) {}

    // 3) بدء الاستماع ومحاولة إثباته.
    return _attemptStart(
      localeId: localeId,
      onDevice: onDevice,
      listenMode: listenMode,
      pauseFor: pauseFor,
      listenFor: listenFor,
    );
  }

  /// محاولة بدء واحدة: تستدعي listen() دون انتظارها بمهلة،
  /// ثم تنتظر حالة listening الفعلية.
  Future<TasmeeStartFailure?> _attemptStart({
    required String localeId,
    required bool onDevice,
    required TasmeeListenMode listenMode,
    required Duration pauseFor,
    required Duration listenFor,
  }) async {
    _setState(TasmeeListenerState.starting);
    _sawListening = false;
    _startErrorCode = null;
    var listenThrew = false;
    String? listenErrorCode;
    // مهم: لا ننتظر مستقبل listen() بمهلة — فهو يُكمل فور قبول
    // المنصة للبدء، وانتظاره بمهلة كان يقتل الجلسة بعد 10 ثوانٍ
    // في التطبيق القديم إن تأخرت المنصة. نستدعيه ونراقب الحالة.
    unawaited(
      _recognizer
          .listen(
            onResult: _onResult,
            onSoundLevel: _onSoundLevel,
            localeId: localeId,
            onDevice: onDevice,
            listenMode: listenMode,
            pauseFor: pauseFor,
            listenFor: listenFor,
          )
          .catchError((Object e) {
            listenThrew = true;
            listenErrorCode = TasmeeSpeech.errorCode(e);
          }),
    );

    // انتظر حالة listening الفعلية — مع خروج مبكر إن وصلت
    // الحالة ولو لحظة، أو وصل خطأ منصة يفسّر الفشل.
    final started = await _waitForStart();
    if (started) {
      _consecutiveFailures = 0;
      _setState(TasmeeListenerState.listening);
      _startWatchdog();
      return null;
    }
    // خطأ منصة أثناء البدء (مثلاً غياب الحزمة العربية دون نت):
    // السبب الحقيقي أولى من المهلة العامة، ويحمل إجراءه
    // (تنزيل الحزمة) بدل «حدّث خدمة التعرف».
    if (_startErrorCode != null) {
      return _fail(TasmeeSpeech.classifyStartError(_startErrorCode!));
    }
    if (listenThrew) {
      return _fail(TasmeeSpeech.classifyListenFailure(
        timedOut: false,
        threw: true,
        errorCode: listenErrorCode,
      ));
    }
    // بدء متأخر محتمل بعد المهلة: ألغِه كي لا يعمل
    // الميكروفون في الخلفية دون أن يعرف المستخدم.
    unawaited(_recognizer.cancel().catchError((_) {}));
    return _fail(TasmeeStartFailure.listenTimeout);
  }

  /// ينتظر بدء الاستماع مع خروج مبكر: ينجح فور وصول حالة
  /// `listening` أو رؤيتها ولو لحظة، ويفشل فور وصول خطأ منصة
  /// أثناء البدء، وإلا بعد مهلة 8 ثوانٍ كاملة.
  Future<bool> _waitForStart() async {
    final deadline =
        DateTime.now().add(TasmeeSpeech.listenStartTimeout);
    while (true) {
      if (_sawListening) return true;
      if (_startErrorCode != null) return false;
      try {
        if (_recognizer.isListening) return true;
      } catch (_) {
        return false;
      }
      if (DateTime.now().isAfter(deadline)) return false;
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  TasmeeStartFailure _fail(TasmeeStartFailure failure) {
    lastFailure = failure;
    _active = false;
    _restartTimer?.cancel();
    _watchdogTimer?.cancel();
    _setState(TasmeeListenerState.error);
    return failure;
  }

  void _onStatus(String status) {
    if (_disposed) return;
    if (status == 'listening') {
      // تُسجَّل ولو لحظة: انتظار البدء ينجح بها حتى لو تبعها
      // خطأ منصة سريع أغلق النافذة قبل أول فحص دوري.
      _sawListening = true;
      if (_state != TasmeeListenerState.listening) {
        _consecutiveFailures = 0;
        _setState(TasmeeListenerState.listening);
      }
    } else if (status == 'notListening' || status == 'done') {
      if (_active && continuous && !_disposed) {
        _scheduleRestart();
      } else if (_active && !continuous) {
        _active = false;
        _setState(TasmeeListenerState.idle);
      }
    }
  }

  void _onError(dynamic error) {
    if (_disposed || !_active) return;
    final code = TasmeeSpeech.errorCode(error);
    // خطأ أثناء محاولة البدء نفسها: سجّله فقط — محاولة البدء
    // المعلّقة هي من يقرر الفشل بسببه الحقيقي؛ إعادة تشغيل
    // هنا كانت تتسابق معها وتخفي السبب بمهلة عامة.
    if (_state == TasmeeListenerState.starting) {
      _startErrorCode ??= code;
      return;
    }
    // أخطاء الصمت المؤقتة: أعد الاستماع فقط.
    if (TasmeeSpeech.isIgnorableError(code)) {
      if (continuous) _scheduleRestart();
      return;
    }
    // خطأ حقيقي أثناء جلسة مستمرة: الاستماع لا يتوقف
    // تلقائياً مهما تكرر الخطأ — يُعاد التشغيل بتراجع
    // تدريجي حتى ينجح أو يوقفه المستخدم بنفسه.
    _consecutiveFailures++;
    if (continuous) {
      _scheduleRestart(
        delay: Duration(
          milliseconds: 300 * _consecutiveFailures.clamp(1, 10),
        ),
      );
      return;
    }
    if (_consecutiveFailures >= maxConsecutiveFailures) {
      lastFailure = TasmeeSpeech.classifyStartError(code);
      _active = false;
      _restartTimer?.cancel();
      _watchdogTimer?.cancel();
      unawaited(_recognizer.stop().catchError((_) {}));
      _setState(TasmeeListenerState.error);
      return;
    }
    _scheduleRestart();
  }

  void _onResult(String text, double? confidence, bool isFinal) {
    if (_disposed || !_active) return;
    if (text.isNotEmpty) _consecutiveFailures = 0;
    _resultsController.add(
      TasmeeListenResult(text: text, confidence: confidence, isFinal: isFinal),
    );
  }

  void _onSoundLevel(double level) {
    if (_disposed) return;
    if (level > 0.05) lastAudibleAt = DateTime.now();
    _soundLevelController.add(level);
  }

  void _scheduleRestart({Duration delay = const Duration(milliseconds: 300)}) {
    if (!_active || !continuous || _disposed) return;
    if (_state == TasmeeListenerState.restarting) return;
    _setState(TasmeeListenerState.restarting);
    _restartTimer?.cancel();
    _restartTimer = Timer(delay, () async {
      if (!_active || !continuous || _disposed) return;
      if (_recognizer.isListening) {
        _setState(TasmeeListenerState.listening);
        return;
      }
      final failure = await _attemptStart(
        localeId: _localeId ?? 'ar-SA',
        onDevice: _onDevice,
        listenMode: _listenMode,
        pauseFor: _pauseFor,
        listenFor: _listenFor,
      );
      // _attemptStart أعاد فشلاً أثناء جلسة مستمرة بدأت
      // بنجاح: لا إيقاف تلقائياً — أعد المحاولة بتراجع
      // تدريجي (حتى 3 ثوانٍ) حتى تنجح أو يوقفها المستخدم.
      if (failure != null) {
        _consecutiveFailures++;
        _active = true;
        _scheduleRestart(
          delay: Duration(
            milliseconds: 300 * _consecutiveFailures.clamp(1, 10),
          ),
        );
      } else {
        _startWatchdog();
      }
    });
  }

  /// حارس الاستماع المستمر: كل ثانيتين، إن كانت الجلسة
  /// نشطة والحالة «يستمع» لكن المنصة لا تستمع فعلاً (موت
  /// صامت بلا حالة ولا خطأ — يحدث على بعض الأجهزة بعد
  /// صمت طويل)، أعد بدء الاستماع فوراً. الإيقاف اليدوي
  /// وحده ينهي الجلسة.
  void _startWatchdog() {
    if (!continuous || _disposed) return;
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_active || !continuous || _disposed) return;
      if (_state == TasmeeListenerState.listening &&
          !_recognizer.isListening) {
        _scheduleRestart();
      }
    });
  }

  /// إيقاف يدوي: ينهي الجلسة الصوتية ويعيد الحالة إلى خامل.
  Future<void> stop() async {
    _active = false;
    _restartTimer?.cancel();
    _watchdogTimer?.cancel();
    try {
      await _recognizer.stop();
    } catch (_) {}
    if (!_disposed) _setState(TasmeeListenerState.idle);
  }

  /// إلغاء فوري (يُستخدم عند فشل البدء المتأخر).
  Future<void> cancel() async {
    _active = false;
    _restartTimer?.cancel();
    _watchdogTimer?.cancel();
    try {
      await _recognizer.cancel();
    } catch (_) {}
    if (!_disposed) _setState(TasmeeListenerState.idle);
  }

  void dispose() {
    _disposed = true;
    _active = false;
    _restartTimer?.cancel();
    _watchdogTimer?.cancel();
    _stateController.close();
    _resultsController.close();
    _soundLevelController.close();
  }
}
