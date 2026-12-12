import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';

/// محاكاة للتعرف الصوتي دون جهاز: تتحكم الاختبارات بكل
/// ما يفعله النظام (تهيئة، لغات، بدء، نتائج، أخطاء، مستويات).
class FakeRecognizer implements SpeechRecognizer {
  FakeRecognizer({
    this.initResult = true,
    this.localesResult = const [
      TasmeeLocale('ar-SA'),
      TasmeeLocale('en-US'),
    ],
    this.listenSetsListening = true,
  });

  bool initResult;
  List<TasmeeLocale> localesResult;
  bool listenSetsListening;

  void Function(String status)? _onStatus;
  void Function(dynamic error)? _onError;
  void Function(String text, double? confidence, bool isFinal)? _onResult;
  void Function(double level)? _onSoundLevel;

  bool _listening = false;
  int listenCallCount = 0;
  int rebindCallCount = 0;

  /// إن كان true يستدعي listen حالة listening لحظة ثم notListening
  /// بعد 10ms — كما تفعل المنصة عند خطأ سريع بعد البدء.
  bool transientListening = false;

  /// رمز خطأ منصة يُستدعى من listen() أثناء البدء (إن حُدد).
  String? listenErrorCode;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    return initResult;
  }

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    rebindCallCount++;
    _onStatus = onStatus;
    _onError = onError;
    return initResult;
  }

  @override
  Future<List<TasmeeLocale>> locales() async => List.of(localesResult);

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
    listenCallCount++;
    _onResult = onResult;
    _onSoundLevel = onSoundLevel;
    if (listenErrorCode != null) {
      _onError?.call(listenErrorCode);
    }
    if (transientListening) {
      _listening = true;
      _onStatus?.call('listening');
      Future.delayed(const Duration(milliseconds: 10), () {
        _listening = false;
        _onStatus?.call('notListening');
      });
      return;
    }
    if (listenSetsListening) {
      _listening = true;
      _onStatus?.call('listening');
    }
  }

  @override
  Future<void> stop() async {
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    _listening = false;
  }

  @override
  bool get isListening => _listening;

  void emitResult(String text, double? confidence, bool isFinal) {
    _onResult?.call(text, confidence, isFinal);
  }

  void emitError(String code) {
    _onError?.call(code);
  }

  void emitStatus(String status) {
    // المنصة الحقيقية تضع isListening=false عند انتهاء الجلسة؛
    // المحاكاة تفعل الشيء نفسه وإلا ظنّ المستمع أن الجلسة
    // ما زالت تعمل فلا يعيد بدءها.
    if (status == 'done' || status == 'notListening') _listening = false;
    _onStatus?.call(status);
  }

  void emitLevel(double level) {
    _onSoundLevel?.call(level);
  }
}

TasmeeListener _listener(
  FakeRecognizer fake, {
  bool continuous = true,
  PermissionStatus permission = PermissionStatus.granted,
}) {
  return TasmeeListener(
    recognizer: fake,
    requestMicrophonePermission: () async => permission,
    continuous: continuous,
  );
}

void main() {
  group('TasmeeListener', () {
    test('start success: listening state is proven, not assumed', () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      expect(failure, isNull);
      expect(listener.state, TasmeeListenerState.listening);
      expect(listener.isListening, isTrue);
      expect(listener.isActive, isTrue);
    });

    test('init failure is reported, never silent', () async {
      final fake = FakeRecognizer(initResult: false);
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      expect(await listener.ensureInitialized(),
          TasmeeStartFailure.initFailed);
      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      expect(failure, TasmeeStartFailure.initFailed);
      expect(listener.state, TasmeeListenerState.error);
      expect(listener.lastFailure, TasmeeStartFailure.initFailed);
      expect(listener.lastErrorMessage, isNotEmpty);
    });

    test('permission denial is an announced failure', () async {
      final fake = FakeRecognizer();
      final listener = _listener(
        fake,
        permission: PermissionStatus.denied,
      );
      addTearDown(listener.dispose);

      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      expect(failure, TasmeeStartFailure.permissionDenied);
      expect(listener.state, TasmeeListenerState.error);
    });

    test('listen timeout when the platform never reports listening',
        () async {
      final fake = FakeRecognizer(listenSetsListening: false);
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      expect(failure, TasmeeStartFailure.listenTimeout);
      expect(listener.state, TasmeeListenerState.error);
    });

    test('restart on done keeps a continuous session alive', () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      expect(listener.state, TasmeeListenerState.listening);

      fake.emitStatus('done');
      await Future.delayed(const Duration(milliseconds: 100));
      expect(listener.state, TasmeeListenerState.restarting);

      await Future.delayed(const Duration(seconds: 1));
      expect(listener.state, TasmeeListenerState.listening);
      expect(fake.listenCallCount, 2);
    });

    test('one-shot mode ends on done instead of restarting', () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake, continuous: false);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      fake.emitStatus('done');
      await Future.delayed(const Duration(milliseconds: 100));
      expect(listener.state, TasmeeListenerState.idle);
      expect(fake.listenCallCount, 1);
    });

    test('ignorable errors only restart, they do not count as failures',
        () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      fake.emitError('error_no_match');
      await Future.delayed(const Duration(milliseconds: 100));
      expect(listener.state, isNot(TasmeeListenerState.error));
      await Future.delayed(const Duration(seconds: 1));
      expect(listener.state, TasmeeListenerState.listening);
    });

    test('continuous listening never stops itself on repeated errors',
        () async {
      // طلب المستخدم 2026-12-12: يستمع إلى أن يوقفه هو بنفسه.
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      for (var i = 0; i < 5; i++) {
        fake.emitError('error_network');
      }
      await Future.delayed(const Duration(milliseconds: 100));
      expect(listener.state, isNot(TasmeeListenerState.error));
      expect(listener.isActive, isTrue);
      // يُعاد التشغيل تلقائياً ويعود للاستماع.
      await Future.delayed(const Duration(seconds: 2));
      expect(listener.state, TasmeeListenerState.listening);
      expect(listener.isActive, isTrue);
      // الإيقاف اليدوي وحده ينهيه.
      await listener.stop();
      expect(listener.isActive, isFalse);
      expect(listener.state, TasmeeListenerState.idle);
    });

    test('watchdog restarts silent death without status or error',
        () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      final callsBefore = fake.listenCallCount;
      // موت صامت: المنصة لا تستمع ولا ترسل حالة ولا خطأ.
      fake.emitStatus('done');
      await Future.delayed(const Duration(seconds: 3));
      expect(fake.listenCallCount, greaterThan(callsBefore));
      expect(listener.state, TasmeeListenerState.listening);
      expect(listener.isActive, isTrue);
    });

    test('results and sound levels stream live', () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      final results = <TasmeeListenResult>[];
      final levels = <double>[];
      listener.results.listen(results.add);
      listener.soundLevels.listen(levels.add);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      fake.emitResult('بسم الله', 0.9, false);
      fake.emitResult('بسم الله الرحمن الرحيم', 0.95, true);
      fake.emitLevel(0.6);
      await Future.delayed(const Duration(milliseconds: 100));

      expect(results.length, 2);
      expect(results.first.text, 'بسم الله');
      expect(results.first.isFinal, isFalse);
      expect(results.last.isFinal, isTrue);
      expect(results.last.confidence, 0.95);
      expect(levels, [0.6]);
      expect(listener.lastAudibleAt, isNotNull);
    });

    test('stop ends the session and returns to idle', () async {
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      await listener.startListening(localeId: 'ar-SA', onDevice: true);
      await listener.stop();
      expect(listener.state, TasmeeListenerState.idle);
      expect(listener.isListening, isFalse);
      expect(listener.isActive, isFalse);
    });

    test('rebind happens on every start, even when already initialized',
        () async {
      // إصلاح سرقة معالجات قناة المنصة: كل بدء يعيد الربط،
      // لا التهيئة الأولى فقط — وإلا سرق مثيل آخر الحالة
      // وانتهت مهلة 8 ثوانٍ دون سبب.
      final fake = FakeRecognizer();
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      expect(
        await listener.startListening(localeId: 'ar-SA', onDevice: true),
        isNull,
      );
      await listener.stop();
      expect(
        await listener.startListening(localeId: 'ar-SA', onDevice: true),
        isNull,
      );
      await listener.stop();
      expect(fake.rebindCallCount, 2);
      expect(fake.listenCallCount, 2);
    });

    test('transient listening window still counts as started, not a timeout',
        () async {
      // المنصة ترسل listening لحظة ثم خطأ/إغلاقاً سريعاً؛
      // الفحص الدوري (100ms) كان يفوت النافذة فيحكم بمهلة
      // 8 ثوانٍ زوراً. الآن تُسجَّل الرؤية ولو لحظة.
      final fake = FakeRecognizer()..transientListening = true;
      final listener = _listener(fake, continuous: false);
      addTearDown(listener.dispose);

      final stopwatch = Stopwatch()..start();
      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      stopwatch.stop();
      expect(failure, isNull);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(listener.state, TasmeeListenerState.listening);
      await listener.stop();
    });

    test('language-not-supported error during start reports the missing pack',
        () async {
      // غياب الحزمة العربية دون نت كان يُخفي وراء مهلة 8 ثوانٍ
      // العامة؛ الآن يُبلَّغ السبب الحقيقي مع إجراء التنزيل.
      // (listenSetsListening: false — المنصة هنا لم ترسل حالة
      // listening أصلاً، بل خطأ اللغة فقط أثناء البدء.)
      final fake = FakeRecognizer(listenSetsListening: false)
        ..listenErrorCode = 'error_language_not_supported';
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      final stopwatch = Stopwatch()..start();
      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      stopwatch.stop();
      expect(failure, TasmeeStartFailure.offlinePackMissing);
      expect(listener.lastFailure, TasmeeStartFailure.offlinePackMissing);
      expect(listener.lastErrorMessage, contains('الحزمة العربية'));
      expect(listener.state, TasmeeListenerState.error);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('language-unavailable error during start also reports the pack',
        () async {
      final fake = FakeRecognizer(listenSetsListening: false)
        ..listenErrorCode = 'error_language_unavailable';
      final listener = _listener(fake);
      addTearDown(listener.dispose);

      final failure = await listener.startListening(
        localeId: 'ar-SA',
        onDevice: true,
      );
      expect(failure, TasmeeStartFailure.offlinePackMissing);
    });
  });
}
