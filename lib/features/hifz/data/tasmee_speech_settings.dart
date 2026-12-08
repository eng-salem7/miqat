import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// وضع التعرف الصوتي في التسميع والبحث الصوتي.
///
/// المشكلة التي يصلحها هذا الملف: التسميع كان يطلب `onDevice: true`
/// دائماً، فإذا لم تكن الحزمة العربية دون نت مثبّتة على الجهاز فشل
/// الاستماع أوفلاين **وأونلاين معاً** — لأن `onDevice` يمنع الرجوع
/// لمحرك قوقل الأونلاين — وكان التطبيق يمنع بدء الجلسة أصلاً ببوابة
/// تنزيل الحزمة. الوضع الافتراضي الآن «تلقائي»: دون نت إن أمكن،
/// وإلا أونلاين عند وجود إنترنت.
enum TasmeeSpeechMode {
  /// تلقائي (الافتراضي): يجرّب دون إنترنت أولاً، وإن لم تكن الحزمة
  /// العربية مثبّتة ينتقل أونلاين عند وجود إنترنت.
  auto,

  /// دون إنترنت فقط: يتطلب الحزمة العربية مثبّتة، ولا يعمل أونلاين.
  offlineOnly,

  /// أونلاين فقط: يحتاج إنترنت، ويعمل حتى دون الحزمة العربية.
  onlineOnly;

  String get label {
    switch (this) {
      case TasmeeSpeechMode.auto:
        return 'تلقائي';
      case TasmeeSpeechMode.offlineOnly:
        return 'دون إنترنت فقط';
      case TasmeeSpeechMode.onlineOnly:
        return 'أونلاين فقط';
    }
  }

  String get hint {
    switch (this) {
      case TasmeeSpeechMode.auto:
        return 'تلقائي: يجرّب دون إنترنت أولاً، وإن لم تكن الحزمة العربية مثبّتة ينتقل أونلاين عند وجود إنترنت.';
      case TasmeeSpeechMode.offlineOnly:
        return 'دون إنترنت فقط: يتطلب الحزمة العربية مثبّتة على الجهاز، ولن يعمل أونلاين.';
      case TasmeeSpeechMode.onlineOnly:
        return 'أونلاين فقط: يحتاج إنترنت، ويعمل حتى دون الحزمة العربية.';
    }
  }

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

/// إعدادات ومساعدات التعرف الصوتي المشتركة بين شاشة التسميع وشاشة
/// المصحف والبحث الصوتي عن الآية.
class TasmeeSpeechSettings {
  TasmeeSpeechSettings._();

  static const String _prefsKey = 'tasmee_speech_mode';

  /// مهلات بدء التعرف الصوتي (صفحة القرآن وشاشة التسميع).
  ///
  /// مكتبة speech_to_text تستدعي قناة المنصة بلا أي مهلة: إن لم
  /// تردّ خدمة التعرف الصوتي على الجهاز (تطبيق Google معطّل أو
  /// الخدمة مشغولة) يعلق `initialize()` أو `locales()` أو
  /// `listen()` إلى الأبد، فيبقى زر التسميع على «إيقاف» بلا أي
  /// خطأ ولا رسالة. كل خطوة في مسار البدء تُغلَّف بإحدى هذه
  /// المهلات، فلا يبقى الزر عالقاً أبداً.
  static const Duration initTimeout = Duration(seconds: 10);
  static const Duration localesTimeout = Duration(seconds: 5);
  static const Duration listenStartTimeout = Duration(seconds: 10);
  static const Duration connectivityTimeout = Duration(seconds: 3);

  /// ينفّذ [future] بمهلة [timeout]؛ عند انتهائها يعيد قيمة
  /// [onTimeout] بدل التعليق. نمط واحد لكل خطوات بدء التعرف،
  /// وقابل للاختبار دون جهاز.
  static Future<T> withTimeout<T>(
    Future<T> future,
    Duration timeout,
    T Function() onTimeout,
  ) {
    return future.timeout(timeout, onTimeout: onTimeout);
  }

  /// يقرأ وضع التعرف المحفوظ (تلقائي إن لم يُحفظ شيء).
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

  /// هل يوجد اتصال إنترنت (WiFi أو بيانات) الآن؟
  ///
  /// بمهلة [connectivityTimeout]: فحص الاتصال نفسه كان بلا مهلة،
  /// فيعلّق مسار بدء التسميع إن تأخرت خدمة الاتصال.
  static Future<bool> hasInternet() async {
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

  /// يختار لغة عربية من لغات التعرف المتاحة على الجهاز، مفضّلاً
  /// `ar_SA`، ثم أي لغة عربية أخرى. يعيد null إن لم توجد عربية
  /// أصلاً — وعندها يجب إخبار المستخدم بدل بدء استماع سيفشل.
  static String? pickArabicLocale(List<stt.LocaleName> locales) {
    for (final locale in locales) {
      if (locale.localeId == 'ar_SA') return 'ar_SA';
    }
    for (final locale in locales) {
      if (locale.localeId.startsWith('ar')) return locale.localeId;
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

  /// رمز خطأ التعرف الصوتي كنص (من `errorMsg` إن وجد).
  static String errorCode(dynamic error) {
    try {
      final msg = (error as dynamic).errorMsg as String?;
      if (msg != null && msg.isNotEmpty) return msg;
    } catch (_) {}
    return error.toString();
  }

  /// أخطاء «صمت مؤقت» لا تُحتسب نحو التحويل إلى نمط مسبار ولا
  /// تُزعج المستخدم: الجهاز لم يسمع شيئاً أو انتهت مهلة الكلام،
  /// فيُعاد الاستماع فقط.
  static bool isIgnorableError(String code) {
    final c = code.toLowerCase();
    return c.contains('no_match') ||
        c.contains('nomatch') ||
        c.contains('speech_timeout');
  }

  /// هل يدل الخطأ على أن التعرف دون نت غير متاح على هذا الجهاز
  /// (فينفع الرجوع الأونلاين مرة واحدة في الوضع التلقائي)؟
  static bool isOfflineFailure(String code) {
    final c = code.toLowerCase();
    return c.contains('on-device') ||
        c.contains('on_device') ||
        c.contains('not_supported') ||
        c.contains('not supported') ||
        c.contains('unsupported') ||
        c.contains('not_available') ||
        c.contains('not available');
  }

  /// يترجم خطأ التعرف الصوتي إلى رسالة عربية واضحة للمستخدم،
  /// بدل `debugPrint` الصامت أو رمز الخطأ الإنجليزي الخام.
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
      return 'التعرف الصوتي دون إنترنت غير متاح على هذا الجهاز — نزّل الحزمة العربية أو بدّل الوضع إلى «تلقائي» أو «أونلاين».';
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
