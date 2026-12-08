import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/tasmee_speech_settings.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  group('TasmeeSpeechSettings.withTimeout', () {
    test('يعيد القيمة الاحتياطية عند تعليق المستقبل (عطل التسميع)', () async {
      // يحاكي مكالمة منصة معلّقة (initialize/locales/listen بلا رد):
      // بلا مهلة كان زر التسميع يبقى على «إيقاف» إلى الأبد.
      final never = Completer<bool>().future;
      final result = await TasmeeSpeechSettings.withTimeout(
        never,
        const Duration(milliseconds: 50),
        () => false,
      );
      expect(result, isFalse);
    });

    test('يعيد قيمة المستقبل السريع دون انتظار المهلة', () async {
      final result = await TasmeeSpeechSettings.withTimeout(
        Future.value(7),
        const Duration(seconds: 5),
        () => 0,
      );
      expect(result, 7);
    });

    test('المهلات مضبوطة: تهيئة 10 ثوانٍ، لغات 5، بدء استماع 10', () {
      expect(TasmeeSpeechSettings.initTimeout, const Duration(seconds: 10));
      expect(
        TasmeeSpeechSettings.localesTimeout,
        const Duration(seconds: 5),
      );
      expect(
        TasmeeSpeechSettings.listenStartTimeout,
        const Duration(seconds: 10),
      );
      expect(
        TasmeeSpeechSettings.connectivityTimeout,
        const Duration(seconds: 3),
      );
    });
  });

  group('TasmeeSpeechSettings.resolveOnDevice', () {
    test('تلقائي مع حزمة: دون نت', () {
      expect(
        TasmeeSpeechSettings.resolveOnDevice(
          mode: TasmeeSpeechMode.auto,
          offlinePackAvailable: true,
          onlineAvailable: true,
        ),
        isTrue,
      );
    });

    test('تلقائي بلا حزمة مع إنترنت: أونلاين', () {
      expect(
        TasmeeSpeechSettings.resolveOnDevice(
          mode: TasmeeSpeechMode.auto,
          offlinePackAvailable: false,
          onlineAvailable: true,
        ),
        isFalse,
      );
    });

    test('تلقائي بلا حزمة ولا إنترنت: محاولة أخيرة دون نت', () {
      expect(
        TasmeeSpeechSettings.resolveOnDevice(
          mode: TasmeeSpeechMode.auto,
          offlinePackAvailable: false,
          onlineAvailable: false,
        ),
        isTrue,
      );
    });

    test('دون إنترنت فقط: دون نت دائماً', () {
      expect(
        TasmeeSpeechSettings.resolveOnDevice(
          mode: TasmeeSpeechMode.offlineOnly,
          offlinePackAvailable: false,
          onlineAvailable: true,
        ),
        isTrue,
      );
    });

    test('أونلاين فقط: أونلاين دائماً', () {
      expect(
        TasmeeSpeechSettings.resolveOnDevice(
          mode: TasmeeSpeechMode.onlineOnly,
          offlinePackAvailable: true,
          onlineAvailable: true,
        ),
        isFalse,
      );
    });
  });

  group('TasmeeSpeechSettings.pickArabicLocale', () {
    test('يفضّل ar_SA', () {
      final locales = [
        stt.LocaleName('en_US', 'English'),
        stt.LocaleName('ar_EG', 'Arabic (Egypt)'),
        stt.LocaleName('ar_SA', 'Arabic (Saudi Arabia)'),
      ];
      expect(TasmeeSpeechSettings.pickArabicLocale(locales), 'ar_SA');
    });

    test('يرجع أي عربية عند غياب ar_SA', () {
      final locales = [
        stt.LocaleName('en_US', 'English'),
        stt.LocaleName('ar_YE', 'Arabic (Yemen)'),
      ];
      expect(TasmeeSpeechSettings.pickArabicLocale(locales), 'ar_YE');
    });

    test('يرجع null عند غياب العربية أصلاً', () {
      final locales = [
        stt.LocaleName('en_US', 'English'),
        stt.LocaleName('fr_FR', 'French'),
      ];
      expect(TasmeeSpeechSettings.pickArabicLocale(locales), isNull);
    });
  });

  group('TasmeeSpeechSettings.describeError', () {
    test('خطأ الإذن يذكر الميكروفون', () {
      expect(
        TasmeeSpeechSettings.describeError('error_insufficient_permissions'),
        contains('الميكروفون'),
      );
    });

    test('خطأ الشبكة يذكر الإنترنت', () {
      expect(
        TasmeeSpeechSettings.describeError('error_network'),
        contains('الإنترنت'),
      );
    });

    test('فشل دون نت يذكر الحزمة العربية', () {
      expect(
        TasmeeSpeechSettings.describeError('error_on-device_not_supported'),
        contains('الحزمة العربية'),
      );
    });

    test('خطأ مجهول يرجع رسالة عامة مع بديل مسبار', () {
      expect(
        TasmeeSpeechSettings.describeError('something_strange'),
        contains('مسبار'),
      );
    });
  });

  group('تصنيف الأخطاء', () {
    test('أخطاء الصمت لا تُحتسب', () {
      expect(TasmeeSpeechSettings.isIgnorableError('error_no_match'), isTrue);
      expect(
        TasmeeSpeechSettings.isIgnorableError('error_speech_timeout'),
        isTrue,
      );
      expect(TasmeeSpeechSettings.isIgnorableError('error_network'), isFalse);
    });

    test('أخطاء دون نت تُميَّز للرجوع الأونلاين', () {
      expect(
        TasmeeSpeechSettings.isOfflineFailure('on-device not supported'),
        isTrue,
      );
      expect(
        TasmeeSpeechSettings.isOfflineFailure('error_network'),
        isFalse,
      );
    });
  });

  group('مهلات الشاشات الثلاث (تسميع الحفظ، البحث الصوتي، الترحيب)', () {
    test('يعيد قائمة لغات فارغة عند تعليق locales()', () async {
      // النمط المستخدم في الشاشات الثلاث: locales() بلا رد يعيد
      // قائمة فارغة فيُعرض خطأ واضح بدل تعليق الشاشة.
      final never = Completer<List<stt.LocaleName>>().future;
      final result =
          await TasmeeSpeechSettings.withTimeout<List<stt.LocaleName>>(
        never,
        const Duration(milliseconds: 50),
        () => const <stt.LocaleName>[],
      );
      expect(result, isEmpty);
    });

    test('يعيد false عند تعليق listen() (بدء استماع لم يبدأ)', () async {
      // النمط المستخدم في الشاشات: listen() بلا رد تنتهي مهلته
      // فيُصنَّف الفشل listenTimeout ويُلغى البدء المتأخر.
      // (قيمة listen() نفسها null دائماً في speech_to_text 7.x،
      // فلا تُقرأ بـ == true — انظر tasmee_listen_start_test.)
      final never = Completer<dynamic>().future;
      final result = await TasmeeSpeechSettings.withTimeout<dynamic>(
        never,
        const Duration(milliseconds: 50),
        () => false,
      );
      expect(result == true, isFalse);
    });

    test('hasInternet لا يعلّق ولا يرمي عند غياب قناة المنصة', () async {
      // في بيئة الاختبار لا توجد قناة منصة للاتصال: الفحص
      // المغلّف بمهلة 3 ثوانٍ يجب أن يكمل بـ false سريعاً،
      // لا أن يعلّق مسار بدء التسميع.
      final result = await TasmeeSpeechSettings.hasInternet()
          .timeout(const Duration(seconds: 5));
      expect(result, isFalse);
    });
  });
}
