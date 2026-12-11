import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// حالة حزمة التعرف الصوتي العربية دون إنترنت على الجهاز.
enum ArabicPackStatus {
  /// لم يُفحص بعد.
  unknown,

  /// جارٍ الفحص.
  checking,

  /// العربية موجودة في لغات التعرف الصوتي على الجهاز — إشارة
  /// تقريبية فقط: لا تثبت تثبيت حزمة دون نت.
  installed,

  /// العربية غير موجودة في لغات التعرف — التسميع الصوتي لن
  /// يعمل دون إنترنت حتى تُنزَّل الحزمة من إعدادات النظام.
  notInstalled,

  /// التعرف الصوتي غير متوفر على هذا الجهاز أصلاً.
  unsupported,
}

/// خدمة حزمة اللغة العربية للتعرف الصوتي دون إنترنت.
///
/// لماذا «مسار النظام» وليس تنزيل نموذج داخل التطبيق؟
/// 1. لا توجد واجهة رسمية في أندرويد تسمح لتطبيق خارجي بتنزيل
///    حزمة التعرف الصوتي دون نت أو تثبيتها؛ الحزمة ملك لخدمات
///    Google الصوتية ولا تُثبَّت إلا من إعدادات النظام أو تطبيق
///    Google. أقصى ما يستطيعه التطبيق هو كشف غيابها وفتح صفحة
///    التنزيل الرسمية مباشرة.
/// 2. البديل الداخلي الممكن (نموذج Vosk عربي) قُيّم ورُفض:
///    أصغر نموذج عربي رسمي vosk-model-ar-mgb2-0.4 بحجم ٣١٨
///    ميغابايت (ومعدل خطأ ١٦٫٤٪ على بيانات أخبار، وليست تلاوة
///    قرآنية)، ويحتاج نحو ٣٠٠ ميغابايت ذاكرة أثناء التشغيل.
/// 3. التنزيل من النظام يحتاج إنترنت مرة واحدة فقط؛ وبعد التثبيت
///    يعمل التسميع دون إنترنت تماماً.
class ArabicSpeechPack {
  ArabicSpeechPack._();

  static final ArabicSpeechPack instance = ArabicSpeechPack._();

  static const MethodChannel _channel = MethodChannel('miqat/speech_pack');

  /// يحوّل نتيجة فحص التعرف إلى حالة حزمة.
  ///
  /// قيد معروف: `locales()` تعيد اللغات التي يدعمها محرك التعرف
  /// (ومنها العربية عادةً) سواء أكانت الحزمة دون نت مثبّتة أم لا؛
  /// فـ `hasArabic == true` لا يثبت تثبيت الحزمة، بل أن العربية
  /// مدعومة. الدليل الحقيقي الوحيد هو سلوكي: بدء استماع دون نت
  /// ينجح فقط عند تثبيت الحزمة. تُستخدم هذه الحالة لعرض تقريبي
  /// في بطاقة الإعدادات فقط، لا لاتخاذ قرار المنع.
  ArabicPackStatus statusFrom({
    required bool speechAvailable,
    required bool hasArabic,
  }) {
    if (!speechAvailable) return ArabicPackStatus.unsupported;
    return hasArabic
        ? ArabicPackStatus.installed
        : ArabicPackStatus.notInstalled;
  }

  /// هل يستطيع التطبيق فتح صفحة تنزيل الحزمة مباشرة؟
  /// أندرويد فقط؛ على iOS تكون العربية مدمجة في النظام.
  bool get isDownloadSupported =>
      defaultTargetPlatform == TargetPlatform.android;

  /// يفتح صفحة تنزيل حزمة التعرف الصوتي دون نت في إعدادات النظام
  /// (إعدادات الإدخال الصوتي). يعيد true إن فُتحت الصفحة.
  Future<bool> openDownloadSettings() async {
    if (!isDownloadSupported) return false;
    try {
      final opened =
          await _channel.invokeMethod<bool>('openVoiceInputSettings');
      if (opened == true) return true;
    } on MissingPluginException {
      // القناة غير مسجلة: بديل أخير.
    } on PlatformException {
      // فشل فتح الصفحة من النظام: بديل أخير.
    }
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// خطوات تنزيل الحزمة العربية من إعدادات النظام، بالعربية.
  static const List<String> downloadSteps = [
    'اضغط زر «تنزيل الحزمة العربية» بالأسفل — ستُفتح صفحة «الإدخال الصوتي» في إعدادات النظام.',
    'اختر «التعرف على الكلام دون إنترنت» (Offline speech recognition).',
    'اختر «العربية» من قائمة اللغات واضغط تنزيل — التنزيل يحتاج إنترنت مرة واحدة فقط.',
    'ارجع إلى التطبيق واضغط «أعد الفحص» — إن ظهرت الحزمة مثبّتة يبدأ التسميع الصوتي فوراً دون إنترنت.',
  ];

  /// المسار اليدوي إن لم تُفتح الصفحة تلقائياً.
  static const String manualSettingsPath =
      'إعدادات النظام > النظام > اللغات والإدخال > الإدخال الصوتي > التعرف على الكلام دون إنترنت > العربية';
}
