import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miqat/features/hifz/data/arabic_normalizer.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_session.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// محاكاة تعرف صوتي لاختبار الفحص الأولي دون نت.
class ProbeFakeRecognizer implements SpeechRecognizer {
  ProbeFakeRecognizer({
    this.initResult = true,
    this.localesResult = const [TasmeeLocale('ar-SA')],
  });

  bool initResult;
  List<TasmeeLocale> localesResult;
  bool _listening = false;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async =>
      initResult;

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async =>
      initResult;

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
    _listening = true;
  }

  @override
  Future<void> stop() async => _listening = false;

  @override
  Future<void> cancel() async => _listening = false;

  @override
  bool get isListening => _listening;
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

  group('normalizeArabicText (تصميم التسميع الأوفلاين)', () {
    test('strips tashkeel and unifies alef forms', () {
      expect(ArabicNormalizer.normalizeArabicText('بِسْمِ اللَّهِ'),
          'بسم الله');
      expect(ArabicNormalizer.normalizeArabicText('أَحْمَدُ'), 'احمد');
      expect(ArabicNormalizer.normalizeArabicText('إِلَٰهَ'), 'اله');
      expect(ArabicNormalizer.normalizeArabicText('آمَنَ'), 'امن');
    });

    test('unifies alef maqsura, taa marbuta and hamza forms', () {
      expect(ArabicNormalizer.normalizeArabicText('مُوسَىٰ'), 'موسي');
      expect(ArabicNormalizer.normalizeArabicText('الصَّلَاةَ'), 'الصلاه');
      expect(ArabicNormalizer.normalizeArabicText('الزَّكَاةَ'), 'الزكاه');
      expect(ArabicNormalizer.normalizeArabicText('الْمُؤْمِنُونَ'), 'المومنون');
      expect(ArabicNormalizer.normalizeArabicText('قَائِلٌ'), 'قايل');
    });

    test('spoken word matches the Uthmani target word after normalizing',
        () {
      final target =
          ArabicNormalizer.normalizeArabicText('ٱلْعَٰلَمِينَ');
      final spoken = ArabicNormalizer.normalizeArabicText('العالمين');
      expect(target, spoken);
    });
  });

  group('matchNextWord (word-by-word following)', () {
    late List<RecitationToken> tokens;

    setUp(() {
      tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
    });

    test('matching spoken word reveals it and advances by one', () {
      final result = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 0,
        spokenWords: ['بِسْمِ'],
      );
      expect(result.matched, isTrue);
      expect(result.nextIndex, 1);
      expect(result.errorType, isNull);
    });

    test('wrong spoken word is a substitution and advances by one', () {
      final result = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 4,
        spokenWords: ['الظالمين'],
      );
      expect(result.matched, isFalse);
      expect(result.errorType, RecitationErrorType.substituted);
      expect(result.nextIndex, 5);
      expect(result.spokenWord, 'الظالمين');
    });

    test('spoken word matching a later word marks the middle as skipped',
        () {
      final result = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 0,
        spokenWords: ['الرحمن'],
      );
      expect(result.matched, isFalse);
      expect(result.errorType, RecitationErrorType.skipped);
      // بسم والله متخطاتان، والرحمن كُشفت: المؤشر بعدها.
      expect(result.nextIndex, 3);
    });

    test('no spoken words: no advance and no error', () {
      final result = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 2,
        spokenWords: const [],
      );
      expect(result.matched, isFalse);
      expect(result.nextIndex, 2);
      expect(result.errorType, isNull);
    });
  });

  group('checkOnDeviceSupport (first check before listening)', () {
    test('initialized + Arabic locale -> supported', () async {
      final listener = TasmeeListener(
        recognizer: ProbeFakeRecognizer(),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      addTearDown(listener.dispose);
      expect(await listener.checkOnDeviceSupport(), isNull);
    });

    test('no Arabic locale -> noArabicLocale', () async {
      final listener = TasmeeListener(
        recognizer: ProbeFakeRecognizer(
          localesResult: const [TasmeeLocale('en-US')],
        ),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      addTearDown(listener.dispose);
      expect(await listener.checkOnDeviceSupport(),
          TasmeeStartFailure.noArabicLocale);
    });

    test('initialization failure -> initFailed', () async {
      final listener = TasmeeListener(
        recognizer: ProbeFakeRecognizer(initResult: false),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      addTearDown(listener.dispose);
      expect(await listener.checkOnDeviceSupport(),
          TasmeeStartFailure.initFailed);
    });
  });

  group('Masbar notice (no generic timeout, session continues)', () {
    test('every start failure maps to a Masbar notice, never a timeout',
        () {
      for (final failure in TasmeeStartFailure.values) {
        final notice = TasmeeSpeech.masbarNoticeFor(failure);
        expect(notice, contains('مسبار'));
        expect(notice, isNot(contains('8 ثوان')));
      }
    });

    test('manual reveal in Misbar advances and loads the next question',
        () async {
      final fake = ProbeFakeRecognizer();
      final listener = TasmeeListener(
        recognizer: fake,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final controller = TasmeeSessionController(
        listener: listener,
        startRecording: ({required int surahNumber}) async => null,
        stopRecording: () async => null,
      );
      addTearDown(() {
        controller.dispose();
        listener.dispose();
      });
      await controller.startSession(
        ayahs: [_ayah1, _ayah2],
        quranData: _quranData,
        surahNumber: 1,
        surahName: 'الفاتحة',
        startsWithBasmala: false,
      );
      controller.switchToMisbar();
      expect(controller.misbarQuestion?.targetWord, 'بِسْمِ');

      // كشف يدوي باللمس: يتقدم المؤشر ويحمّل سؤال الكلمة التالية.
      controller.revealCurrent();
      expect(controller.currentIndex, 1);
      expect(controller.misbarQuestion?.targetWord, 'اللَّهِ');
    });
  });
}
