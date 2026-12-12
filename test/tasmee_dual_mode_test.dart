import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_session.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// محاكاة للتعرف الصوتي تتحكم بفشل كل وضع على حدة:
/// تفشل دون نت برمز [failOfflineWith]، وتفشل أونلاين برمز
/// [failOnlineWith]، وتنجح في الوضع الذي لا رمز فشل له.
class DualFakeRecognizer implements SpeechRecognizer {
  DualFakeRecognizer({
    this.failOfflineWith,
    this.failOnlineWith,
    this.localesResult = const [
      TasmeeLocale('ar-SA'),
      TasmeeLocale('en-US'),
    ],
  });

  String? failOfflineWith;
  String? failOnlineWith;
  List<TasmeeLocale> localesResult;

  void Function(String status)? _onStatus;
  void Function(dynamic error)? _onError;
  void Function(String text, double? confidence, bool isFinal)? _onResult;

  bool _listening = false;
  final List<bool> listenAttempts = [];

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    return true;
  }

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    return true;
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
    listenAttempts.add(onDevice);
    _onResult = onResult;
    final failureCode = onDevice ? failOfflineWith : failOnlineWith;
    if (failureCode != null) {
      _onError?.call(failureCode);
      return;
    }
    _listening = true;
    _onStatus?.call('listening');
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
}

const _ayah1 = Ayah(
  number: 1,
  numberInSurah: 1,
  surahNumber: 1,
  text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
  normalizedText: 'بسم الله الرحمن الرحيم',
  juz: 1,
  page: 1,
);
const _ayah2 = Ayah(
  number: 2,
  numberInSurah: 2,
  surahNumber: 1,
  text: 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
  normalizedText: 'الحمد لله رب العالمين',
  juz: 1,
  page: 1,
);
const _surah1 = Surah(
  number: 1,
  name: 'الفاتحة',
  englishName: 'Al-Fatiha',
  englishNameTranslation: 'The Opening',
  revelationType: 'Meccan',
  ayahs: [_ayah1, _ayah2],
);
final _quranData = QuranData(
  surahs: [_surah1],
  pages: {
    1: [_ayah1, _ayah2],
  },
  juzs: {
    1: [_ayah1, _ayah2],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    TasmeeSpeech.hasInternetOverride = null;
  });

  group('Tasmee explicit offline/online buttons + immediate Masbar', () {
    late DualFakeRecognizer fake;
    late TasmeeListener listener;
    late TasmeeSessionController controller;

    TasmeeSessionController makeController(DualFakeRecognizer fakeRecognizer) {
      listener = TasmeeListener(
        recognizer: fakeRecognizer,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      controller = TasmeeSessionController(
        listener: listener,
        startRecording: ({required int surahNumber}) async => null,
        stopRecording: () async => null,
      );
      addTearDown(() {
        controller.dispose();
        listener.dispose();
      });
      return controller;
    }

    Future<void> startSession({
      TasmeeSpeechMode mode = TasmeeSpeechMode.offlineOnly,
    }) async {
      await controller.startSession(
        ayahs: [_ayah1, _ayah2],
        quranData: _quranData,
        surahNumber: 1,
        surahName: 'الفاتحة',
        startsWithBasmala: false,
        mode: mode,
      );
    }

    test('offline pack missing -> immediate Masbar, no automatic online',
        () async {
      // حالة هاتف المستخدم: الحزمة العربية غير مثبّتة،
      // والإنترنت موجود — مع ذلك لا محاولة أونلاين تلقائية
      // قبل مسبار: مسبار فوراً دون توقف ودون طلب إنترنت.
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer(
        failOfflineWith: 'error_language_not_supported',
      );
      makeController(fake);
      await startSession();

      expect(fake.listenAttempts, [true]);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.useMisbar, isTrue);
      expect(controller.masbarAuto, isTrue);
      expect(controller.masbarNotice, contains('مسبار'));
      expect(controller.errorMessage, isNull);
      expect(controller.showPackGate, isFalse);

      // الأونلاين خيار لاحق صريح فقط: من داخل مسبار يعمل.
      final onlineOk = await controller.tryOnlineVoice();
      expect(onlineOk, isTrue);
      expect(fake.listenAttempts, [true, false]);
      expect(controller.useMisbar, isFalse);
      expect(controller.listeningOnDevice, isFalse);
      expect(controller.isListening, isTrue);

      // النص الحي والمتابعة يعملان في الوضع الأونلاين أيضاً.
      fake.emitResult('بسم الله', null, false);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(controller.liveTranscript, 'بسم الله');
    });

    test('online-only fails -> immediate Masbar, retry recovers', () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer(
        failOnlineWith: 'error_network',
      );
      makeController(fake);
      await startSession(mode: TasmeeSpeechMode.onlineOnly);

      // الوضع الأونلاين الصريح فشل: مسبار فوراً دون رجوع تلقائي.
      expect(fake.listenAttempts, [false]);
      expect(controller.useMisbar, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);

      fake.failOnlineWith = null;
      await controller.retryVoice();
      expect(controller.useMisbar, isFalse);
      expect(controller.listeningOnDevice, isFalse);
      expect(controller.isListening, isTrue);
    });

    test('both explicit buttons fail -> Masbar stays with online notice',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer(
        failOfflineWith: 'error_language_not_supported',
        failOnlineWith: 'error_network',
      );
      makeController(fake);
      await startSession();

      // فشل دون نت: مسبار فوراً، بلا محاولة أونلاين تلقائية
      // وبلا رسالة مهلة عامة.
      expect(fake.listenAttempts, [true]);
      expect(controller.useMisbar, isTrue);
      expect(controller.errorMessage, isNull);

      // زر الأون لاين الصريح من مسبار يفشل أيضاً: تبقى
      // الجلسة في مسبار مع إشعار يوجّه إلى زر الأوف لاين،
      // لا شاشة خطأ ولا مهلة 8 ثوانٍ.
      final onlineOk = await controller.tryOnlineVoice();
      expect(onlineOk, isFalse);
      expect(fake.listenAttempts, [true, false]);
      expect(controller.useMisbar, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.speechMode, TasmeeSpeechMode.onlineOnly);
      expect(controller.errorMessage, isNull);
      expect(controller.masbarNotice, contains('أون لاين'));
      expect(controller.masbarNotice, contains('زر «أوف لاين»'));
      expect(controller.masbarNotice, isNot(contains('8 ثوان')));
      expect(controller.isListening, isFalse);
    });

    test('offline fails and no internet -> immediate Masbar', () async {
      TasmeeSpeech.hasInternetOverride = () async => false;
      fake = DualFakeRecognizer(
        failOfflineWith: 'error_language_not_supported',
      );
      makeController(fake);
      await startSession();

      // بلا إنترنت لا معنى لمحاولة أونلاين: محاولة دون نت فقط،
      // ثم مسبار فوراً دون توقف.
      expect(fake.listenAttempts, [true]);
      expect(controller.useMisbar, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.errorMessage, isNull);

      // تجربة الأونلاين الصريحة بلا إنترنت: تبقى في مسبار.
      final onlineOk = await controller.tryOnlineVoice();
      expect(onlineOk, isFalse);
      expect(controller.useMisbar, isTrue);
    });

    test('no Arabic locale but internet -> Masbar first, online on demand',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer(
        localesResult: const [TasmeeLocale('en-US')],
      );
      makeController(fake);
      await startSession();

      expect(fake.listenAttempts, isEmpty);
      expect(controller.useMisbar, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.showPackGate, isFalse);

      final onlineOk = await controller.tryOnlineVoice();
      expect(onlineOk, isTrue);
      expect(fake.listenAttempts, [false]);
      expect(controller.errorMessage, isNull);
      expect(controller.listeningOnDevice, isFalse);
    });

    test('default session is offline button only, even with internet',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer();
      makeController(fake);
      await startSession();

      expect(controller.speechMode, TasmeeSpeechMode.offlineOnly);
      expect(fake.listenAttempts, [true]);
      expect(controller.listeningOnDevice, isTrue);
      expect(controller.isListening, isTrue);
    });

    test('online button starts online without Arabic offline locale',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer(
        localesResult: const [TasmeeLocale('en-US')],
      );
      makeController(fake);
      await startSession(mode: TasmeeSpeechMode.onlineOnly);

      expect(controller.speechMode, TasmeeSpeechMode.onlineOnly);
      expect(fake.listenAttempts, [false]);
      expect(controller.useMisbar, isFalse);
      expect(controller.listeningOnDevice, isFalse);
      expect(controller.isListening, isTrue);
    });

    test('online button without internet -> Masbar, no listen attempt',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => false;
      fake = DualFakeRecognizer();
      makeController(fake);
      await startSession(mode: TasmeeSpeechMode.onlineOnly);

      expect(fake.listenAttempts, isEmpty);
      expect(controller.useMisbar, isTrue);
      expect(controller.lastVoiceFailure, TasmeeStartFailure.noInternet);
      expect(controller.masbarNotice, contains('زر «أوف لاين»'));

      final offlineOk = await controller.tryOfflineVoice();
      expect(offlineOk, isTrue);
      expect(fake.listenAttempts, [true]);
      expect(controller.speechMode, TasmeeSpeechMode.offlineOnly);
      expect(controller.listeningOnDevice, isTrue);
    });

    test('pressing the other button switches mode and keeps session',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => true;
      fake = DualFakeRecognizer();
      makeController(fake);
      await startSession();
      expect(fake.listenAttempts, [true]);

      await controller.toggleVoice(mode: TasmeeSpeechMode.onlineOnly);
      expect(fake.listenAttempts, [true, false]);
      expect(controller.speechMode, TasmeeSpeechMode.onlineOnly);
      expect(controller.listeningOnDevice, isFalse);
      expect(controller.isListening, isTrue);

      // ضغط الزر النشط نفسه يوقف الصوت فقط.
      await controller.toggleVoice(mode: TasmeeSpeechMode.onlineOnly);
      expect(controller.voiceEnabled, isFalse);
      expect(controller.phase, TasmeeSessionPhase.active);

      await controller.toggleVoice(mode: TasmeeSpeechMode.offlineOnly);
      expect(fake.listenAttempts, [true, false, true]);
      expect(controller.speechMode, TasmeeSpeechMode.offlineOnly);
      expect(controller.listeningOnDevice, isTrue);
      expect(controller.isListening, isTrue);
    });

    test('no Arabic locale and no internet -> Masbar, not the pack gate',
        () async {
      TasmeeSpeech.hasInternetOverride = () async => false;
      fake = DualFakeRecognizer(
        localesResult: const [TasmeeLocale('en-US')],
      );
      makeController(fake);
      await startSession();

      expect(fake.listenAttempts, isEmpty);
      expect(controller.showPackGate, isFalse);
      expect(controller.useMisbar, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);
    });
  });
}
