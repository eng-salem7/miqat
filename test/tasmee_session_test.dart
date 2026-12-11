import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_session.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// محاكاة للتعرف الصوتي دون جهاز (نسخة اختبار الجلسة).
class FakeRecognizer implements SpeechRecognizer {
  FakeRecognizer({
    this.initResult = true,
    this.localesResult = const [
      TasmeeLocale('ar-SA'),
      TasmeeLocale('en-US'),
    ],
  });

  bool initResult;
  List<TasmeeLocale> localesResult;

  void Function(String status)? _onStatus;
  void Function(String text, double? confidence, bool isFinal)? _onResult;

  bool _listening = false;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    return initResult;
  }

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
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
    _onResult = onResult;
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

Future<void> _settle() => Future.delayed(const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TasmeeSessionController', () {
    late FakeRecognizer fake;
    late TasmeeListener listener;
    late TasmeeSessionController controller;
    late List<RecitationWordResult> loggedMistakes;
    late int alertCount;
    late String? recordedAudioPath;

    TasmeeSessionController makeController(FakeRecognizer fakeRecognizer) {
      listener = TasmeeListener(
        recognizer: fakeRecognizer,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      loggedMistakes = [];
      alertCount = 0;
      recordedAudioPath = null;
      controller = TasmeeSessionController(
        listener: listener,
        startRecording: ({required int surahNumber}) async {
          recordedAudioPath = '/tmp/test-session.m4a';
          return recordedAudioPath;
        },
        stopRecording: () async => recordedAudioPath,
        onMistake: ({
          required RecitationWordResult result,
          required String audioPath,
          required String surahName,
        }) async {
          loggedMistakes.add(result);
        },
        onErrorAlert: () {
          alertCount++;
        },
      );
      addTearDown(() {
        controller.dispose();
        listener.dispose();
      });
      return controller;
    }

    Future<void> startController() async {
      fake = FakeRecognizer();
      makeController(fake);
      await controller.startSession(
        ayahs: [_ayah1, _ayah2],
        quranData: _quranData,
        surahNumber: 1,
        surahName: 'الفاتحة',
        startsWithBasmala: false,
      );
    }

    test('startSession starts listening offline with no error', () async {
      await startController();
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.listeningState, TasmeeListenerState.listening);
      expect(controller.isListening, isTrue);
      expect(controller.errorMessage, isNull);
      expect(controller.voiceEnabled, isTrue);
      expect(controller.totalWords, 8);
      // التسجيل يبدأ بعد تأكيد الاستماع فقط.
      expect(controller.audioRecordingActive, isTrue);
      expect(controller.sessionAudioPath, '/tmp/test-session.m4a');
    });

    test('partial result drives live follow without committing', () async {
      await startController();
      fake.emitResult('بسم الله', 0.9, false);
      await _settle();
      expect(controller.liveTranscript, 'بسم الله');
      expect(controller.liveMatchedCount, 2);
      expect(controller.liveComplete, isTrue);
      expect(controller.currentIndex, 0);
      expect(controller.correctCount, 0);

      // «ال» حرفان: بادئة منتصف الكلمة، تُحسب مسموعة دون اكتمال.
      fake.emitResult('بسم ال', 0.9, false);
      await _settle();
      expect(controller.liveMatchedCount, 2);
      expect(controller.liveComplete, isFalse);
    });

    test('final result advances and counts correct words', () async {
      await startController();
      fake.emitResult('بسم الله الرحمن الرحيم', 0.9, true);
      await _settle();
      expect(controller.currentIndex, 4);
      expect(controller.correctCount, 4);
      expect(controller.sessionMistakes, isEmpty);
      expect(controller.liveTranscript, isEmpty);
    });

    test('full correct recitation finishes the session', () async {
      await startController();
      fake.emitResult('بسم الله الرحمن الرحيم', 0.9, true);
      await _settle();
      fake.emitResult('الحمد لله رب العالمين', 0.9, true);
      await _settle();
      expect(controller.correctCount, 8);
      expect(controller.phase, TasmeeSessionPhase.finished);
    });

    test('substituted word alerts, is logged, and calls onMistake',
        () async {
      await startController();
      fake.emitResult('بسم الله الرحمن الرحيم', 0.9, true);
      await _settle();
      fake.emitResult('الحمد لله رب الظالمين', 0.9, true);
      await _settle();

      expect(controller.correctCount, 7);
      expect(controller.substitutedCount, 1);
      expect(controller.sessionMistakes.length, 1);
      expect(controller.sessionMistakes.first.isSubstituted, isTrue);
      expect(controller.activeAlert, contains('الظالمين'));
      expect(controller.activeAlert, contains('الصواب'));
      expect(alertCount, 1);
      expect(loggedMistakes.length, 1);
      expect(loggedMistakes.first.spokenWord, 'الظالمين');
      expect(controller.mistakeIndices, contains(7));
    });

    test('skipped word is recorded without an alert', () async {
      await startController();
      fake.emitResult('بسم الرحمن الرحيم', 0.9, true);
      await _settle();

      expect(controller.correctCount, 3);
      expect(controller.skippedCount, 1);
      expect(controller.currentIndex, 4);
      expect(loggedMistakes.length, 1);
      expect(loggedMistakes.first.isSkipped, isTrue);
      expect(alertCount, 0);
      expect(controller.activeAlert, isNull);
    });

    test('low-confidence final is committed as a definite error',
        () async {
      await startController();
      fake.emitResult('بسم العالمين', 0.2, true);
      await _settle();
      expect(controller.substitutedCount, 1);
      expect(controller.uncertainBanner, isNull);
    });

    test('no Arabic locale switches immediately to Misbar, no pack gate',
        () async {
      fake = FakeRecognizer(localesResult: const [TasmeeLocale('en-US')]);
      makeController(fake);
      await controller.startSession(
        ayahs: [_ayah1, _ayah2],
        quranData: _quranData,
        surahNumber: 1,
        surahName: 'الفاتحة',
        startsWithBasmala: false,
      );
      // دون إنترنت أولاً: لا عربية في الجهاز تعني تحويلاً فورياً
      // إلى مسبار التفاعلي دون توقف ودون بوابة حزمة تحجب الجلسة.
      expect(controller.showPackGate, isFalse);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.useMisbar, isTrue);
      expect(controller.masbarAuto, isTrue);
      expect(controller.masbarNotice, contains('مسبار'));
      expect(controller.errorMessage, isNull);
    });

    test('init failure switches to Misbar and retryVoice recovers', () async {
      fake = FakeRecognizer(initResult: false);
      makeController(fake);
      await controller.startSession(
        ayahs: [_ayah1, _ayah2],
        quranData: _quranData,
        surahNumber: 1,
        surahName: 'الفاتحة',
        startsWithBasmala: false,
      );
      expect(controller.useMisbar, isTrue);
      expect(controller.masbarAuto, isTrue);
      expect(controller.phase, TasmeeSessionPhase.active);
      expect(controller.lastVoiceFailure, TasmeeStartFailure.initFailed);
      expect(controller.voiceEnabled, isFalse);

      fake.initResult = true;
      await controller.retryVoice();
      await _settle();
      expect(controller.useMisbar, isFalse);
      expect(controller.listeningState, TasmeeListenerState.listening);
      expect(controller.errorMessage, isNull);
    });

    test('toggleVoice stops and restarts listening', () async {
      await startController();
      await controller.toggleVoice();
      await _settle();
      expect(controller.voiceEnabled, isFalse);
      expect(controller.listeningState, TasmeeListenerState.idle);
      await controller.toggleVoice();
      await _settle();
      expect(controller.voiceEnabled, isTrue);
      expect(controller.listeningState, TasmeeListenerState.listening);
    });

    test('revealCurrent marks the current word as manually revealed',
        () async {
      await startController();
      controller.revealCurrent();
      expect(controller.manualRevealed, contains(0));
    });

    test('Misbar: correct answer advances, wrong answer alerts', () async {
      await startController();
      controller.switchToMisbar();
      expect(controller.useMisbar, isTrue);
      final question = controller.misbarQuestion;
      expect(question, isNotNull);

      await controller.answerMisbar(question!.correctIndex);
      expect(controller.correctCount, 1);
      expect(controller.currentIndex, 1);
      expect(alertCount, 0);
    });

    test('Misbar: wrong answer counts a substitution and alerts', () async {
      await startController();
      controller.switchToMisbar();
      final question = controller.misbarQuestion;
      expect(question, isNotNull);
      final wrongIndex = (question!.correctIndex + 1) % question.options.length;

      await controller.answerMisbar(wrongIndex);
      expect(controller.substitutedCount, 1);
      expect(controller.activeAlert, contains('الصواب'));
      expect(alertCount, 1);
    });

    test('stopSession returns to setup', () async {
      await startController();
      await controller.stopSession();
      expect(controller.phase, TasmeeSessionPhase.setup);
      expect(controller.listeningState, TasmeeListenerState.idle);
    });
  });
}
