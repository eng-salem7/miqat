import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// وضع التعرف الصوتي في التسميع والبحث الصوتي.
///
/// في التسميع زرّان صريحان منفصلان: «أوف لاين» هو الأساسي
/// والافتراضي، ويبدأ محلياً فقط (`onDevice: true`، ‏ar-SA)
/// ولا ينتقل أونلاين تلقائياً أبداً؛ و«أون لاين» زر آخر مستقل
/// يبدأ عبر الإنترنت فقط عند ضغطه. إن تعذّر الوضع الذي اختاره
/// المستخدم ينتقل التسميع فوراً إلى نمط مسبار التفاعلي دون
/// توقف، ويستطيع عندها ضغط الزر الآخر بنفسه. يبقى الوضع
/// التلقائي للبحث الصوتي فقط، لا لأزرار التسميع.
enum TasmeeSpeechMode {
  /// دون إنترنت فقط: يتطلب الحزمة العربية مثبّتة، ولا ينتقل
  /// أونلاين أبداً — الصوت يبقى على الجهاز.
  offlineOnly,

  /// تلقائي: مزدوج للبحث الصوتي فقط. في التسميع يُحوَّل أي
  /// اختيار تلقائي قديم محفوظ إلى «أوف لاين» الصريح.
  auto,

  /// أونلاين فقط: يحتاج إنترنت، ويعمل حتى دون الحزمة العربية،
  /// ويرجع دون نت عند تعذّر الشبكة.
  onlineOnly;

  String get label {
    switch (this) {
      case TasmeeSpeechMode.offlineOnly:
        return 'أوف لاين';
      case TasmeeSpeechMode.auto:
        return 'تلقائي';
      case TasmeeSpeechMode.onlineOnly:
        return 'أون لاين';
    }
  }

  String get hint {
    switch (this) {
      case TasmeeSpeechMode.offlineOnly:
        return 'أوف لاين: يعمل دون إنترنت تماماً بعد تثبيت الحزمة العربية على الجهاز، والصوت لا يخرج من جهازك أبداً. إن تعذّر ينتقل التسميع إلى مسبار، ويمكنك ضغط زر «أون لاين» بنفسك.';
      case TasmeeSpeechMode.auto:
        return 'تلقائي: يجرّب دون إنترنت أولاً، وإن تعذّر ينتقل فوراً إلى نمط مسبار التفاعلي دون توقف ودون طلب إنترنت — ويمكنك من داخل مسبار تجربة الصوت أونلاين لاحقاً.';
      case TasmeeSpeechMode.onlineOnly:
        return 'أون لاين: يحتاج إنترنت، ويعمل حتى دون الحزمة العربية. إن تعذّر ينتقل التسميع إلى مسبار، ويمكنك ضغط زر «أوف لاين» بنفسك.';
    }
  }

  /// الوضع الصريح الذي تستخدمه أزرار التسميع: لا يوجد زر
  /// تلقائي، فأي قيمة تلقائية قديمة تعني «أوف لاين» الأساسي.
  TasmeeSpeechMode get explicitTasmeeMode => this == TasmeeSpeechMode.onlineOnly
      ? TasmeeSpeechMode.onlineOnly
      : TasmeeSpeechMode.offlineOnly;

  bool get isOnline => explicitTasmeeMode == TasmeeSpeechMode.onlineOnly;

  /// الافتراضي عند غياب قيمة محفوظة أو قيمة غير معروفة:
  /// التلقائي المزدوج.
  static TasmeeSpeechMode fromName(String? name) {
    switch (name) {
      case 'offlineOnly':
        return TasmeeSpeechMode.offlineOnly;
      case 'onlineOnly':
        return TasmeeSpeechMode.onlineOnly;
      case 'auto':
      default:
        return TasmeeSpeechMode.auto;
    }
  }
}

/// سبب فشل بدء جلسة استماع صوتي، لعرض رسالة تشخيصية دقيقة
/// بدل الرسالة العامة الواحدة — وبدل الفشل الصامت.
/// كل سبب يحمل إجراءً واضحاً يستطيع المستخدم تنفيذه.
enum TasmeeStartFailure {
  /// رفض المستخدم إذن الميكروفون (أو سُحب).
  permissionDenied,

  /// فشلت تهيئة التعرف (initialize أعاد false).
  initFailed,

  /// انتهت مهلة التهيئة (10 ثوانٍ) دون رد من الخدمة.
  initTimeout,

  /// لا توجد لغة عربية في لغات التعرف على الجهاز.
  noArabicLocale,

  /// وضع «دون إنترنت فقط» بلا حزمة عربية مثبّتة.
  offlinePackMissing,

  /// وضع «أونلاين فقط» بلا اتصال إنترنت.
  noInternet,

  /// رفضت المنصة بدء الاستماع (رمى listen() استثناءً، مثلاً
  /// الخدمة غير متوفرة أو الميكروفون مشغول).
  listenRejected,

  /// انتهت مهلة بدء الاستماع دون وصول حالة `listening`.
  listenTimeout,

  /// الميكروفون مشغول بتطبيق آخر (من رمز خطأ المنصة).
  micBusy,

  /// فشل الوضعان معاً في الوضع المزدوج: لا دون نت (الحزمة
  /// العربية غير مثبّتة أو تعذّر البدء) ولا أونلاين (لا إنترنت
  /// أو تعذّرت خدمة التعرف الأونلاين). يُعرض بدل مهلة عامة.
  dualModeFailed,
}

extension TasmeeStartFailureMessage on TasmeeStartFailure {
  String get message {
    switch (this) {
      case TasmeeStartFailure.permissionDenied:
        return 'إذن الميكروفون مرفوض — امنحه من إعدادات التطبيق ثم أعد المحاولة.';
      case TasmeeStartFailure.initFailed:
        return 'تعذّرت تهيئة التعرف الصوتي على هذا الجهاز — تأكد من وجود خدمة التعرف الصوتي (Google) ومنح إذن الميكروفون، ثم أعد المحاولة.';
      case TasmeeStartFailure.initTimeout:
        return 'انتهت مهلة تهيئة التعرف الصوتي (10 ثوانٍ) دون رد من خدمة التعرف على الجهاز — تأكد من وجود خدمة التعرف الصوتي (Google) وأنها محدّثة، ثم أعد المحاولة.';
      case TasmeeStartFailure.noArabicLocale:
        return 'لا توجد لغة عربية في التعرف الصوتي على هذا الجهاز — أضف العربية من إعدادات النظام أو استخدم «نمط مسبار».';
      case TasmeeStartFailure.offlinePackMissing:
        return 'التسميع أوف لاين يحتاج الحزمة العربية مثبّتة على الجهاز — نزّلها من إعدادات النظام، أو اضغط زر «أون لاين».';
      case TasmeeStartFailure.noInternet:
        return 'التسميع أون لاين يحتاج إنترنت — تحقق من الاتصال أو اضغط زر «أوف لاين».';
      case TasmeeStartFailure.listenRejected:
        return 'رفضت خدمة التعرف الصوتي بدء الاستماع — تأكد من وجود خدمة التعرف الصوتي (Google) وأنها محدّثة، ثم أعد المحاولة.';
      case TasmeeStartFailure.listenTimeout:
        return 'انتهت مهلة بدء الاستماع (8 ثوانٍ) دون أن تبدأ خدمة التعرف — أعد المحاولة، وإن تكرر فحدّث خدمة التعرف الصوتي (Google).';
      case TasmeeStartFailure.micBusy:
        return 'الميكروفون مستخدم من تطبيق آخر — أغلق التطبيقات التي تستخدم الميكروفون ثم أعد المحاولة.';
      case TasmeeStartFailure.dualModeFailed:
        return 'تعذّر التسميع أوف لاين وأون لاين معاً — الحزمة العربية أوف لاين غير مثبّتة على الجهاز، وتعذّر التعرف أون لاين أيضاً. نزّل الحزمة العربية من إعدادات النظام، أو تحقق من الإنترنت وحدّث خدمة التعرف الصوتي (Google)، ثم أعد المحاولة.';
    }
  }
}

/// مساعدات خالصة (Pure Dart) لمسار بدء التعرف الصوتي، مشتركة
/// بين التسميع والبحث الصوتي ووضع التسميع في صفحة المصحف.
/// بلا أي حالة: كل دالة تتلقى مدخلاتها صراحةً وتعيد نتيجتها،
/// فيسهل اختبارها دون جهاز.
class TasmeeSpeech {
  TasmeeSpeech._();

  static const String _prefsKey = 'tasmee_speech_mode';

  /// مهلات بدء التعرف الصوتي.
  ///
  /// مكتبة speech_to_text تستدعي قناة المنصة بلا أي مهلة: إن لم
  /// تردّ خدمة التعرف الصوتي على الجهاز يعلق `initialize()` أو
  /// `locales()` أو `listen()` إلى الأبد. كل خطوة في مسار البدء
  /// تُغلَّف بإحدى هذه المهلات، فلا يبقى أي زر عالقاً أبداً.
  /// ملاحظة: مهلة `listen()` لا تنطبق على مستقبل `listen()` نفسه
  /// (فهو يُكمل فور بدء المنصة للاستماع، ولا ينتظر انتهاء الجلسة)،
  /// بل على انتظار حالة `listening` الفعلية — انظر
  /// [TasmeeListener.startListening].
  static const Duration initTimeout = Duration(seconds: 10);
  static const Duration localesTimeout = Duration(seconds: 5);
  static const Duration listenStartTimeout = Duration(seconds: 8);
  static const Duration connectivityTimeout = Duration(seconds: 3);

  /// ينفّذ [future] بمهلة [timeout]؛ عند انتهائها يعيد قيمة
  /// [onTimeout] بدل التعليق.
  static Future<T> withTimeout<T>(
    Future<T> future,
    Duration timeout,
    T Function() onTimeout,
  ) {
    return future.timeout(timeout, onTimeout: onTimeout);
  }

  /// ينتظر حتى تصبح خدمة التعرف في حالة استماع فعلاً.
  ///
  /// الإشارة الصحيحة الوحيدة لنجاح `listen()` في
  /// speech_to_text 7.x هي وصول حالة `listening` عبر `onStatus`
  /// (أي `speech.isListening == true`)؛ فقيمة `listen()` نفسها
  /// `null` دائماً ولا تثبت شيئاً.
  static Future<bool> waitForListening({
    required bool Function() isListening,
    Duration timeout = listenStartTimeout,
    Duration pollInterval = const Duration(milliseconds: 100),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      try {
        if (isListening()) return true;
      } catch (_) {
        return false;
      }
      if (DateTime.now().isAfter(deadline)) return false;
      await Future.delayed(pollInterval);
    }
  }

  /// يقرأ وضع التعرف المحفوظ («تلقائي» المزدوج إن لم يُحفظ شيء).
  static Future<TasmeeSpeechMode> loadMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return TasmeeSpeechMode.fromName(prefs.getString(_prefsKey));
    } catch (_) {
      return TasmeeSpeechMode.auto;
    }
  }

  /// يحفظ وضع التعرف الذي اختاره المستخدم.
  static Future<void> saveMode(TasmeeSpeechMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, mode.name);
    } catch (_) {}
  }

  /// تجاوز اختباري لفحص الاتصال: تُعيّنه الاختبارات فقط
  /// لمحاكاة وجود إنترنت أو غيابه دون جهاز حقيقي.
  @visibleForTesting
  static Future<bool> Function()? hasInternetOverride;

  /// هل يوجد اتصال إنترنت (WiFi أو بيانات) الآن؟ بمهلة.
  static Future<bool> hasInternet() async {
    final override = hasInternetOverride;
    if (override != null) return override();
    try {
      final results = await withTimeout<List<ConnectivityResult>>(
        Connectivity().checkConnectivity(),
        connectivityTimeout,
        () => const <ConnectivityResult>[ConnectivityResult.none],
      );
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// يختار لغة عربية من معرّفات لغات التعرف المتاحة على الجهاز،
  /// مفضّلاً `ar_SA`، ثم أي لغة عربية أخرى. يعيد null إن لم توجد
  /// عربية أصلاً — وعندها يجب إخبار المستخدم بدل بدء استماع سيفشل.
  static String? pickArabicLocale(Iterable<String> localeIds) {
    for (final id in localeIds) {
      if (id == 'ar_SA') return 'ar_SA';
    }
    for (final id in localeIds) {
      if (id.startsWith('ar')) return id;
    }
    return null;
  }

  /// يقرر هل يُطلب التعرف على الجهاز (`onDevice: true`) أم أونلاين.
  static bool resolveOnDevice({
    required TasmeeSpeechMode mode,
    required bool offlinePackAvailable,
    required bool onlineAvailable,
  }) {
    switch (mode) {
      case TasmeeSpeechMode.offlineOnly:
        return true;
      case TasmeeSpeechMode.onlineOnly:
        return false;
      case TasmeeSpeechMode.auto:
        if (offlinePackAvailable) return true;
        if (onlineAvailable) return false;
        // لا حزمة ولا إنترنت: محاولة أخيرة دون نت، وسيفشل
        // برسالة واضحة بدل الصمت.
        return true;
    }
  }

  /// هل يستحق فشل بدءٍ ما محاولةً واحدة بالوضع الآخر
  /// (أونلاين ↔ دون إنترنت)؟ القاعدة تحفظ خصوصية وضع
  /// «دون إنترنت» الصريح وتسمح بالرجوع حيث لا يُرسَل الصوت
  /// إلى خادم:
  /// - رفض الإذن أو انشغال الميكروفون: السبب نفسه في
  ///   الوضعين، فلا رجوع أبداً (المحاولة الثانية ستفشل حتماً).
  /// - جرّبنا دون نت وفشل: الرجوع أونلاين مسموح في الوضع
  ///   التلقائي فقط، وعند وجود إنترنت.
  /// - جرّبنا أونلاين وفشل: الرجوع دون نت لا يرسل الصوت
  ///   لأي خادم، فيُسمح به في التلقائي والأونلاين معاً.
  ///
  /// ملاحظة: مسارا التسميع (جلسة التسميع وصفحة المصحف) لم
  /// يعودا يستخدمان هذه المحاولة التلقائية: فشل دون نت
  /// يحوّلهما فوراً إلى نمط مسبار، والأونلاين خيار لاحق
  /// صريح من داخل مسبار. تبقى هذه الدالة للاختبار والبحث
  /// الصوتي، حيث الرجوع التلقائي ما زال مناسباً.
  static bool shouldFallback({
    required TasmeeSpeechMode mode,
    required bool triedOnDevice,
    required TasmeeStartFailure failure,
    required bool onlineAvailable,
  }) {
    if (failure == TasmeeStartFailure.permissionDenied ||
        failure == TasmeeStartFailure.micBusy) {
      return false;
    }
    if (triedOnDevice) {
      if (mode != TasmeeSpeechMode.auto) return false;
      return onlineAvailable;
    }
    return mode != TasmeeSpeechMode.offlineOnly;
  }

  /// عند فشل المحاولة الأولى في الوضع التلقائي دون أن تُتاح
  /// المحاولة الثانية (لا إنترنت للرجوع أونلاين بعد فشل دون نت):
  /// يحوّل الفشل إلى فشل مزدوج يسمّي السببين معاً وإجرائهما،
  /// بدل رسالة الحزمة وحدها التي تنصح بالتلقائي وهو مفعّل
  /// أصلاً. عند رفض الإذن أو انشغال الميكروفون يبقى السبب
  /// الواحد الواضح كما هو.
  static TasmeeStartFailure maybeDualFailure({
    required TasmeeSpeechMode mode,
    required bool triedOnDevice,
    required TasmeeStartFailure failure,
    required bool onlineAvailable,
  }) {
    if (mode == TasmeeSpeechMode.auto &&
        triedOnDevice &&
        !onlineAvailable &&
        failure != TasmeeStartFailure.permissionDenied &&
        failure != TasmeeStartFailure.micBusy) {
      return TasmeeStartFailure.dualModeFailed;
    }
    return failure;
  }

  /// رسالة قصيرة تُعرض أثناء الانتقال التلقائي إلى الوضع الآخر.
  static String fallbackMessage({required bool toOnline}) => toOnline
      ? 'تعذّر بدء التعرف أوف لاين — سأحاول أون لاين.'
      : 'تعذّر بدء التعرف أون لاين — سأحاول أوف لاين.';

  /// إشعار الانتقال الفوري إلى نمط مسبار عند تعذّر الصوت دون نت:
  /// يسمّي السبب الحقيقي ويؤكد أن الجلسة مستمرة باللمس دون
  /// توقف، وأن تجربة الصوت أونلاين خيار لاحق من داخل مسبار.
  /// لا يحمل أي خطأ عام ولا مهلة — مسبار هو المسار لا شاشة خطأ.
  static String masbarNoticeFor(
    TasmeeStartFailure failure, {
    bool online = false,
  }) {
    switch (failure) {
      case TasmeeStartFailure.permissionDenied:
        return 'إذن الميكروفون مرفوض، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، ويمكنك منح الإذن ثم إعادة المحاولة صوتياً.';
      case TasmeeStartFailure.micBusy:
        return 'الميكروفون مستخدم من تطبيق آخر، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، وأعد المحاولة صوتياً بعد إغلاق التطبيق الآخر.';
      case TasmeeStartFailure.noArabicLocale:
      case TasmeeStartFailure.offlinePackMissing:
        return 'التعرف الصوتي أوف لاين غير متاح على هذا الجهاز (الحزمة العربية غير مثبّتة)، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، ويمكنك تنزيل الحزمة العربية أو ضغط زر «أون لاين».';
      case TasmeeStartFailure.noInternet:
        return 'لا يوجد اتصال إنترنت للتسميع أون لاين، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، أو اضغط زر «أوف لاين».';
      case TasmeeStartFailure.dualModeFailed:
        return 'تعذّر التسميع أوف لاين وأون لاين معاً، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، ويمكنك تنزيل الحزمة العربية أو التحقق من الإنترنت ثم إعادة المحاولة صوتياً.';
      case TasmeeStartFailure.initFailed:
      case TasmeeStartFailure.initTimeout:
        return online
            ? 'تعذّرت تهيئة التعرف الصوتي أون لاين، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، أو اضغط زر «أوف لاين».'
            : 'تعذّرت تهيئة التعرف الصوتي أوف لاين، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، أو اضغط زر «أون لاين».';
      case TasmeeStartFailure.listenRejected:
      case TasmeeStartFailure.listenTimeout:
        return online
            ? 'تعذّر بدء الاستماع أون لاين، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، أو اضغط زر «أوف لاين».'
            : 'تعذّر بدء الاستماع أوف لاين على هذا الجهاز، فانتقل التسميع إلى نمط مسبار التفاعلي — أكمل باللمس دون توقف، أو اضغط زر «أون لاين».';
    }
  }

  /// رمز خطأ التعرف الصوتي كنص (من `errorMsg` إن وجد).
  static String errorCode(dynamic error) {
    try {
      final msg = (error as dynamic).errorMsg as String?;
      if (msg != null && msg.isNotEmpty) return msg;
    } catch (_) {}
    return error.toString();
  }

  /// أخطاء «صمت مؤقت» لا تُحتسب نحو إيقاف الاستماع ولا تُزعج
  /// المستخدم: الجهاز لم يسمع شيئاً أو انتهت مهلة الكلام،
  /// فيُعاد الاستماع فقط.
  static bool isIgnorableError(String code) {
    final c = code.toLowerCase();
    return c.contains('no_match') ||
        c.contains('nomatch') ||
        c.contains('speech_timeout');
  }

  /// هل يدل الخطأ على أن التعرف دون نت غير متاح على هذا الجهاز
  /// (فينفع الرجوع الأونلاين مرة واحدة في الوضع التلقائي)؟
  /// تشمل رموز المنصة لغياب اللغة دون نت
  /// (`error_language_not_supported` / `error_language_unavailable`).
  static bool isOfflineFailure(String code) {
    final c = code.toLowerCase();
    return c.contains('on-device') ||
        c.contains('on_device') ||
        c.contains('not_supported') ||
        c.contains('not supported') ||
        c.contains('unsupported') ||
        c.contains('not_available') ||
        c.contains('not available') ||
        c.contains('language_not_supported') ||
        c.contains('language_unavailable') ||
        c.contains('unavailable');
  }

  /// يصنّف رمز خطأ منصة وصل أثناء بدء الاستماع إلى سبب دقيق
  /// يحمل إجراءه: غياب اللغة دون نت → غياب الحزمة العربية
  /// (مع خطوات التنزيل)، والميكروفون المشغول → micBusy،
  /// وغيرها → رفض البدء. لا يعيد مهلة عامة أبداً.
  static TasmeeStartFailure classifyStartError(String errorCode) {
    final c = errorCode.toLowerCase();
    if (c.contains('busy') || c.contains('recognizer_busy')) {
      return TasmeeStartFailure.micBusy;
    }
    if (isOfflineFailure(c)) {
      return TasmeeStartFailure.offlinePackMissing;
    }
    if (c.contains('permission') || c.contains('insufficient')) {
      return TasmeeStartFailure.permissionDenied;
    }
    return TasmeeStartFailure.listenRejected;
  }

  /// يصنّف فشل استدعاء `listen()` إلى سبب دقيق.
  static TasmeeStartFailure classifyListenFailure({
    required bool timedOut,
    required bool threw,
    String? errorCode,
  }) {
    if (timedOut) return TasmeeStartFailure.listenTimeout;
    if (threw) {
      final c = (errorCode ?? '').toLowerCase();
      if (c.contains('busy') || c.contains('recognizer_busy')) {
        return TasmeeStartFailure.micBusy;
      }
      return TasmeeStartFailure.listenRejected;
    }
    return TasmeeStartFailure.listenRejected;
  }

  /// يترجم خطأ التعرف الصوتي إلى رسالة عربية واضحة للمستخدم،
  /// بدل رمز الخطأ الإنجليزي الخام.
  static String describeError(dynamic error) {
    final c = errorCode(error).toLowerCase();
    if (c.contains('permission') || c.contains('insufficient')) {
      return 'إذن الميكروفون مرفوض — امنحه من إعدادات التطبيق ثم أعد المحاولة.';
    }
    if (c.contains('busy') || c.contains('recognizer_busy')) {
      return 'خدمة التعرف الصوتي مشغولة بتطبيق آخر — أغلق التطبيقات التي تستخدم الميكروفون ثم أعد المحاولة.';
    }
    if (c.contains('network')) {
      return 'تعذّر الاتصال بخدمة التعرف الصوتي — تحقق من الإنترنت ثم أعد المحاولة.';
    }
    if (isOfflineFailure(c)) {
      return 'التعرف الصوتي أوف لاين غير متاح على هذا الجهاز — نزّل الحزمة العربية أو اضغط زر «أون لاين».';
    }
    if (c.contains('audio')) {
      return 'تعذّر الوصول إلى الميكروفون — تأكد أنه غير مستخدم من تطبيق آخر ثم أعد المحاولة.';
    }
    if (c.contains('server') || c.contains('client')) {
      return 'خدمة التعرف الصوتي تعذّرت مؤقتاً — أعد المحاولة بعد قليل.';
    }
    if (isIgnorableError(c)) {
      return 'لم يُسمع صوت — تكلّم بصوت أوضح وأقرب إلى الميكروفون.';
    }
    return 'تعذّر التعرف الصوتي — أعد المحاولة، أو استخدم «نمط مسبار» باللمس.';
  }
}
