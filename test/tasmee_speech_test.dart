import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';

void main() {
  group('TasmeeSpeechMode', () {
    test('defaults to auto (dual mode) when nothing is saved', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await TasmeeSpeech.loadMode(), TasmeeSpeechMode.auto);
      expect(TasmeeSpeechMode.fromName(null), TasmeeSpeechMode.auto);
      expect(TasmeeSpeechMode.fromName('bogus'), TasmeeSpeechMode.auto);
      expect(TasmeeSpeechMode.fromName('auto'), TasmeeSpeechMode.auto);
      expect(TasmeeSpeechMode.fromName('offlineOnly'),
          TasmeeSpeechMode.offlineOnly);
      expect(TasmeeSpeechMode.fromName('onlineOnly'),
          TasmeeSpeechMode.onlineOnly);
    });

    test('save/load round-trips the mode', () async {
      SharedPreferences.setMockInitialValues({});
      await TasmeeSpeech.saveMode(TasmeeSpeechMode.auto);
      expect(await TasmeeSpeech.loadMode(), TasmeeSpeechMode.auto);
      await TasmeeSpeech.saveMode(TasmeeSpeechMode.onlineOnly);
      expect(await TasmeeSpeech.loadMode(), TasmeeSpeechMode.onlineOnly);
    });

    test('tasmee buttons are explicit: auto means offline, online stays online',
        () {
      expect(TasmeeSpeechMode.auto.explicitTasmeeMode,
          TasmeeSpeechMode.offlineOnly);
      expect(TasmeeSpeechMode.offlineOnly.explicitTasmeeMode,
          TasmeeSpeechMode.offlineOnly);
      expect(TasmeeSpeechMode.onlineOnly.explicitTasmeeMode,
          TasmeeSpeechMode.onlineOnly);
      expect(TasmeeSpeechMode.offlineOnly.label, 'أوف لاين');
      expect(TasmeeSpeechMode.onlineOnly.label, 'أون لاين');
      expect(TasmeeSpeechMode.offlineOnly.isOnline, isFalse);
      expect(TasmeeSpeechMode.onlineOnly.isOnline, isTrue);
    });

    test('every mode has a label and a hint', () {
      for (final mode in TasmeeSpeechMode.values) {
        expect(mode.label, isNotEmpty);
        expect(mode.hint, isNotEmpty);
      }
    });
  });

  group('pickArabicLocale', () {
    test('prefers ar_SA, then any Arabic, else null', () {
      expect(TasmeeSpeech.pickArabicLocale(['en_US', 'ar_SA', 'ar_EG']),
          'ar_SA');
      expect(
          TasmeeSpeech.pickArabicLocale(['en_US', 'ar_EG']), 'ar_EG');
      expect(TasmeeSpeech.pickArabicLocale(['en_US', 'fr_FR']), isNull);
      expect(TasmeeSpeech.pickArabicLocale([]), isNull);
    });
  });

  group('resolveOnDevice', () {
    test('offlineOnly is always on-device, onlineOnly never', () {
      expect(
          TasmeeSpeech.resolveOnDevice(
            mode: TasmeeSpeechMode.offlineOnly,
            offlinePackAvailable: false,
            onlineAvailable: true,
          ),
          isTrue);
      expect(
          TasmeeSpeech.resolveOnDevice(
            mode: TasmeeSpeechMode.onlineOnly,
            offlinePackAvailable: true,
            onlineAvailable: true,
          ),
          isFalse);
    });

    test('auto prefers the pack, falls back online, else tries offline', () {
      expect(
          TasmeeSpeech.resolveOnDevice(
            mode: TasmeeSpeechMode.auto,
            offlinePackAvailable: true,
            onlineAvailable: true,
          ),
          isTrue);
      expect(
          TasmeeSpeech.resolveOnDevice(
            mode: TasmeeSpeechMode.auto,
            offlinePackAvailable: false,
            onlineAvailable: true,
          ),
          isFalse);
      expect(
          TasmeeSpeech.resolveOnDevice(
            mode: TasmeeSpeechMode.auto,
            offlinePackAvailable: false,
            onlineAvailable: false,
          ),
          isTrue);
    });
  });

  group('dual-mode fallback', () {
    test('offline failure falls back online in auto when internet exists',
        () {
      expect(
        TasmeeSpeech.shouldFallback(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.offlinePackMissing,
          onlineAvailable: true,
        ),
        isTrue,
      );
      expect(
        TasmeeSpeech.shouldFallback(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.listenTimeout,
          onlineAvailable: true,
        ),
        isTrue,
      );
      // بلا إنترنت لا معنى لمحاولة أونلاين.
      expect(
        TasmeeSpeech.shouldFallback(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.offlinePackMissing,
          onlineAvailable: false,
        ),
        isFalse,
      );
    });

    test('online failure falls back offline in auto and onlineOnly', () {
      for (final mode in [
        TasmeeSpeechMode.auto,
        TasmeeSpeechMode.onlineOnly,
      ]) {
        expect(
          TasmeeSpeech.shouldFallback(
            mode: mode,
            triedOnDevice: false,
            failure: TasmeeStartFailure.listenRejected,
            onlineAvailable: false,
          ),
          isTrue,
        );
        expect(
          TasmeeSpeech.shouldFallback(
            mode: mode,
            triedOnDevice: false,
            failure: TasmeeStartFailure.noInternet,
            onlineAvailable: false,
          ),
          isTrue,
        );
      }
    });

    test('explicit offlineOnly never falls back online (privacy)', () {
      expect(
        TasmeeSpeech.shouldFallback(
          mode: TasmeeSpeechMode.offlineOnly,
          triedOnDevice: true,
          failure: TasmeeStartFailure.offlinePackMissing,
          onlineAvailable: true,
        ),
        isFalse,
      );
    });

    test('permission and mic-busy never fall back (same in both modes)',
        () {
      for (final failure in [
        TasmeeStartFailure.permissionDenied,
        TasmeeStartFailure.micBusy,
      ]) {
        expect(
          TasmeeSpeech.shouldFallback(
            mode: TasmeeSpeechMode.auto,
            triedOnDevice: true,
            failure: failure,
            onlineAvailable: true,
          ),
          isFalse,
        );
        expect(
          TasmeeSpeech.shouldFallback(
            mode: TasmeeSpeechMode.auto,
            triedOnDevice: false,
            failure: failure,
            onlineAvailable: true,
          ),
          isFalse,
        );
      }
    });

    test('fallback messages name the direction in Arabic', () {
      expect(
        TasmeeSpeech.fallbackMessage(toOnline: true),
        contains('أون لاين'),
      );
      expect(
        TasmeeSpeech.fallbackMessage(toOnline: false),
        contains('أوف لاين'),
      );
    });

    test('offline failure with no internet becomes a dual failure', () {
      expect(
        TasmeeSpeech.maybeDualFailure(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.offlinePackMissing,
          onlineAvailable: false,
        ),
        TasmeeStartFailure.dualModeFailed,
      );
      // مع إنترنت يبقى السبب وحده (لأن الرجوع أونلاين متاح).
      expect(
        TasmeeSpeech.maybeDualFailure(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.offlinePackMissing,
          onlineAvailable: true,
        ),
        TasmeeStartFailure.offlinePackMissing,
      );
      // الإذن والميكروفون سببان وحيدان واضحان دائماً.
      expect(
        TasmeeSpeech.maybeDualFailure(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: true,
          failure: TasmeeStartFailure.permissionDenied,
          onlineAvailable: false,
        ),
        TasmeeStartFailure.permissionDenied,
      );
    });

    test('dual failure names both modes and both fixes', () {
      final message = TasmeeStartFailure.dualModeFailed.message;
      expect(message, contains('أوف لاين'));
      expect(message, contains('أون لاين'));
      expect(message, contains('الحزمة العربية'));
      expect(message, contains('الإنترنت'));
    });
  });

  group('Masbar notice for explicit buttons', () {
    test('offline failure points to the online button', () {
      final notice = TasmeeSpeech.masbarNoticeFor(
        TasmeeStartFailure.offlinePackMissing,
      );
      expect(notice, contains('مسبار'));
      expect(notice, contains('زر «أون لاين»'));
    });

    test('online failure points to the offline button', () {
      final notice = TasmeeSpeech.masbarNoticeFor(
        TasmeeStartFailure.listenRejected,
        online: true,
      );
      expect(notice, contains('مسبار'));
      expect(notice, contains('أون لاين'));
      expect(notice, contains('زر «أوف لاين»'));
    });
  });

  group('failure classification', () {
    test('classifyListenFailure distinguishes timeout, busy, rejection', () {
      expect(
          TasmeeSpeech.classifyListenFailure(timedOut: true, threw: false),
          TasmeeStartFailure.listenTimeout);
      expect(
          TasmeeSpeech.classifyListenFailure(
            timedOut: false,
            threw: true,
            errorCode: 'recognizer_busy',
          ),
          TasmeeStartFailure.micBusy);
      expect(
          TasmeeSpeech.classifyListenFailure(
            timedOut: false,
            threw: true,
            errorCode: 'error_network',
          ),
          TasmeeStartFailure.listenRejected);
      expect(
          TasmeeSpeech.classifyListenFailure(timedOut: false, threw: false),
          TasmeeStartFailure.listenRejected);
    });

    test('classifyStartError maps platform codes to the real cause', () {
      expect(
        TasmeeSpeech.classifyStartError('error_language_not_supported'),
        TasmeeStartFailure.offlinePackMissing,
      );
      expect(
        TasmeeSpeech.classifyStartError('error_language_unavailable'),
        TasmeeStartFailure.offlinePackMissing,
      );
      expect(
        TasmeeSpeech.classifyStartError('error_busy'),
        TasmeeStartFailure.micBusy,
      );
      expect(
        TasmeeSpeech.classifyStartError('error_permission'),
        TasmeeStartFailure.permissionDenied,
      );
      expect(
        TasmeeSpeech.classifyStartError('error_unknown'),
        TasmeeStartFailure.listenRejected,
      );
    });

    test('ignorable errors are silence/timeout only', () {
      expect(TasmeeSpeech.isIgnorableError('error_no_match'), isTrue);
      expect(TasmeeSpeech.isIgnorableError('error_speech_timeout'), isTrue);
      expect(TasmeeSpeech.isIgnorableError('error_network'), isFalse);
      expect(TasmeeSpeech.isIgnorableError('error_busy'), isFalse);
    });

    test('offline failures are on-device unavailability', () {
      expect(TasmeeSpeech.isOfflineFailure('on-device not supported'),
          isTrue);
      expect(TasmeeSpeech.isOfflineFailure('error_not_available'), isTrue);
      expect(TasmeeSpeech.isOfflineFailure('error_network'), isFalse);
    });

    test('every failure has a non-empty Arabic message', () {
      for (final failure in TasmeeStartFailure.values) {
        expect(failure.message, isNotEmpty);
      }
      expect(TasmeeStartFailure.permissionDenied.message,
          contains('الميكروفون'));
      expect(TasmeeStartFailure.noArabicLocale.message, contains('العربية'));
      expect(TasmeeStartFailure.listenTimeout.message, isNotEmpty);
    });

    test('describeError translates raw errors to Arabic guidance', () {
      expect(TasmeeSpeech.describeError('permission denied'),
          contains('الميكروفون'));
      expect(TasmeeSpeech.describeError('recognizer_busy'),
          contains('مشغولة'));
      expect(TasmeeSpeech.describeError('error_network'),
          contains('الإنترنت'));
      expect(TasmeeSpeech.describeError('on-device not supported'),
          contains('أوف لاين'));
    });
  });

  group('timeouts', () {
    test('withTimeout returns the value, or the fallback on timeout', () async {
      final fast = await TasmeeSpeech.withTimeout<String>(
        Future.value('ok'),
        const Duration(milliseconds: 100),
        () => 'late',
      );
      expect(fast, 'ok');
      final slow = await TasmeeSpeech.withTimeout<String>(
        Future.delayed(const Duration(seconds: 2), () => 'ok'),
        const Duration(milliseconds: 100),
        () => 'late',
      );
      expect(slow, 'late');
    });

    test('waitForListening returns true once listening, false on timeout',
        () async {
      var listening = false;
      Future.delayed(const Duration(milliseconds: 150), () {
        listening = true;
      });
      expect(
          await TasmeeSpeech.waitForListening(
            isListening: () => listening,
            timeout: const Duration(seconds: 2),
            pollInterval: const Duration(milliseconds: 50),
          ),
          isTrue);
      expect(
          await TasmeeSpeech.waitForListening(
            isListening: () => false,
            timeout: const Duration(milliseconds: 200),
            pollInterval: const Duration(milliseconds: 50),
          ),
          isFalse);
    });
  });
}
