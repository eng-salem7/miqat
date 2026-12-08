import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/hifz/data/tasmee_speech_settings.dart';

void main() {
  group('انحدار: listen() في speech_to_text 7.x لا تعيد bool', () {
    test('مستقبل listen() الناجح يُكمل بـ null — فحص == true خطأ أبداً', () async {
      // السبب الجذري لفشل التسميع على جهاز سالم (ديسمبر 2026):
      // `SpeechToText.listen()` تعيد Future<dynamic> يُكمل بـ null،
      // والقيمة bool تبقى داخل المكتبة ولا تُرجَع. فكان
      // `listenResult == true` خطأً أبداً، ويفشل كل بدء تسميع
      // ويُلغى فوراً رغم أن الخدمة بدأت فعلاً. الإشارة الصحيحة
      // الوحيدة هي حالة `listening` (انظر waitForListening).
      final result = await TasmeeSpeechSettings.withTimeout<dynamic>(
        Future<dynamic>.value(),
        const Duration(seconds: 5),
        () => false,
      );
      expect(result == true, isFalse);
      expect(result, isNull);
    });
  });

  group('TasmeeSpeechSettings.waitForListening', () {
    test('يرجع true فوراً إن كان الاستماع بدأ أصلاً', () async {
      final ok = await TasmeeSpeechSettings.waitForListening(
        isListening: () => true,
        timeout: const Duration(seconds: 1),
      );
      expect(ok, isTrue);
    });

    test('يرجع true عندما تبدأ حالة الاستماع أثناء الانتظار', () async {
      var listening = false;
      unawaited(
        Future.delayed(const Duration(milliseconds: 150), () {
          listening = true;
        }),
      );
      final ok = await TasmeeSpeechSettings.waitForListening(
        isListening: () => listening,
        timeout: const Duration(seconds: 2),
      );
      expect(ok, isTrue);
    });

    test('يرجع false عند انتهاء المهلة دون بدء فعلي', () async {
      final ok = await TasmeeSpeechSettings.waitForListening(
        isListening: () => false,
        timeout: const Duration(milliseconds: 250),
        pollInterval: const Duration(milliseconds: 50),
      );
      expect(ok, isFalse);
    });

    test('يرجع false إن رمى فحص الحالة', () async {
      final ok = await TasmeeSpeechSettings.waitForListening(
        isListening: () => throw StateError('no plugin'),
        timeout: const Duration(seconds: 1),
      );
      expect(ok, isFalse);
    });
  });

  group('TasmeeSpeechSettings.classifyListenFailure', () {
    test('المهلة → listenTimeout', () {
      expect(
        TasmeeSpeechSettings.classifyListenFailure(
          timedOut: true,
          threw: false,
        ),
        SpeechStartFailure.listenTimeout,
      );
    });

    test('استثناء برمز مشغول → micBusy', () {
      expect(
        TasmeeSpeechSettings.classifyListenFailure(
          timedOut: false,
          threw: true,
          errorCode: 'error_recognizer_busy',
        ),
        SpeechStartFailure.micBusy,
      );
    });

    test('استثناء عام → listenRejected', () {
      expect(
        TasmeeSpeechSettings.classifyListenFailure(
          timedOut: false,
          threw: true,
          errorCode: 'error_server',
        ),
        SpeechStartFailure.listenRejected,
      );
    });

    test('بلا مهلة ولا استثناء → listenRejected (رفض صامت)', () {
      expect(
        TasmeeSpeechSettings.classifyListenFailure(
          timedOut: false,
          threw: false,
        ),
        SpeechStartFailure.listenRejected,
      );
    });
  });

  group('TasmeeSpeechSettings.describeStartFailure', () {
    test('المهلة تذكر المدة وخدمة التعرف', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.listenTimeout,
      );
      expect(msg, contains('10 ثوانٍ'));
      expect(msg, contains('Google'));
    });

    test('رفض البدء يذكر خدمة التعرف', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.listenRejected,
      );
      expect(msg, contains('Google'));
    });

    test('الميكروفون المشغول يذكر إغلاق التطبيقات الأخرى', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.micBusy,
      );
      expect(msg, contains('تطبيق آخر'));
    });

    test('غياب الحزمة يذكر التنزيل والوضع التلقائي', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.offlinePackMissing,
      );
      expect(msg, contains('الحزمة'));
      expect(msg, contains('تلقائي'));
    });

    test('غياب الإنترنت يذكر الاتصال والوضع التلقائي', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.noInternet,
      );
      expect(msg, contains('إنترنت'));
      expect(msg, contains('تلقائي'));
    });

    test('غياب العربية يذكر إضافة اللغة أو مسبار', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.noArabicLocale,
      );
      expect(msg, contains('العربية'));
      expect(msg, contains('مسبار'));
    });

    test('فشل التهيئة يذكر الخدمة والميكروفون', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.initFailed,
      );
      expect(msg, contains('Google'));
      expect(msg, contains('الميكروفون'));
    });

    test('مهلة التهيئة تذكر المدة', () {
      final msg = TasmeeSpeechSettings.describeStartFailure(
        SpeechStartFailure.initTimeout,
      );
      expect(msg, contains('10 ثوانٍ'));
    });
  });
}
