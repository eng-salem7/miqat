import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miqat/features/hifz/data/arabic_normalizer.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_session.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// محاكاة للتعرف الصوتي تسجّل معاملات كل محاولة استماع
/// (اللغة ووضع دون إنترنت) — للتحقق من أن أول محاولة
/// دون إنترنت وبالعربية (ASR).
class RecordingFakeRecognizer implements SpeechRecognizer {
  void Function(String status)? _onStatus;
  void Function(String text, double? confidence, bool isFinal)? _onResult;

  bool _listening = false;

  /// كل محاولة استماع: (localeId, onDevice).
  final List<(String, bool)> listenAttempts = [];

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    return true;
  }

  @override
  Future<bool> rebind({
    required void Function(String status) onStatus,
    required void Function(dynamic error) onError,
  }) async {
    _onStatus = onStatus;
    return true;
  }

  @override
  Future<List<TasmeeLocale>> locales() async => const [
        TasmeeLocale('ar-SA'),
        TasmeeLocale('en-US'),
      ];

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
    listenAttempts.add((localeId, onDevice));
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

  group('1) ASR — التعرف على الكلام العربي دون إنترنت أولاً', () {
    test('أول محاولة استماع دون إنترنت وبالعربية ar-SA', () async {
      final fake = RecordingFakeRecognizer();
      final listener = TasmeeListener(
        recognizer: fake,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final controller = TasmeeSessionController(
        listener: listener,
        startRecording: ({required int surahNumber}) async => null,
        stopRecording: () async => null,
        onMistake: ({
          required RecitationWordResult result,
          required String audioPath,
          required String surahName,
        }) async {},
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
      await _settle();

      expect(fake.listenAttempts, isNotEmpty);
      // onDevice: true أولاً (EXTRA_PREFER_OFFLINE في أندرويد)،
      // وlocaleId عربي ar-SA.
      expect(fake.listenAttempts.first.$1, 'ar-SA');
      expect(fake.listenAttempts.first.$2, isTrue);
      expect(controller.isListening, isTrue);
    });
  });

  group('2) Quran Text Matching — التطبيع والمطابقة كلمة بكلمة', () {
    test('normalizeArabicText يزيل التشكيل ويوحّد الهمزات والألفات',
        () {
      expect(
        ArabicNormalizer.normalizeArabicText('بِسْمِ اللَّهِ الرَّحْمَٰنِ'),
        // الألف الخنجرية (ٰ) تُطبع ألفاً: الرحمن -> الرحمان.
        'بسم الله الرحمان',
      );
      expect(
        ArabicNormalizer.normalizeArabicText('إِنَّا أَنْزَلْنَاهُ'),
        'انا انزلناه',
      );
      expect(
        ArabicNormalizer.normalizeArabicText('آمنوا'),
        'امنوا',
      );
      expect(
        ArabicNormalizer.normalizeArabicText('مُؤْمِنُونَ'),
        'مومنون',
      );
      expect(
        ArabicNormalizer.normalizeArabicText('ٱلصَّلَوٰةَ'),
        // واو تحمل ألفاً خنجرية (وٰ) تنهار إلى ألف: الصلواة -> الصلاه.
        'الصلاه',
      );
    });

    test('matchNextWord يتقدم آية كاملة كلمة بكلمة', () {
      final tokens = RecitationEngine.buildTokens([_ayah1]);
      expect(tokens.length, 4);
      var index = 0;
      for (final word in ['بسم', 'الله', 'الرحمن', 'الرحيم']) {
        final step = RecitationEngine.matchNextWord(
          tokens: tokens,
          currentWordIndex: index,
          spokenWords: [word],
        );
        expect(step.matched, isTrue, reason: 'الكلمة $word يجب أن تطابق');
        expect(step.nextIndex, index + 1);
        expect(step.results.length, 1);
        expect(step.results.first.isCorrect, isTrue);
        index = step.nextIndex;
      }
      expect(index, 4);
    });

    test('matchNextWord يسجّل التخطي ثم يطابق الكلمة اللاحقة', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final step = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 0,
        spokenWords: ['الرحمن'],
      );
      expect(step.matched, isFalse);
      expect(step.errorType, RecitationErrorType.skipped);
      // بسم والله متخطاتان، والرحمن مطابقة: المؤشر 3.
      expect(step.nextIndex, 3);
      expect(step.results.length, 3);
      expect(step.results[0].isSkipped, isTrue);
      expect(step.results[1].isSkipped, isTrue);
      expect(step.results[2].isCorrect, isTrue);
    });
  });

  group('3) Forced Alignment — محاذاة تقريبية من النتائج الجزئية', () {
    test('نتيجة جزئية كاملة تطابق كلمتين دون جزئية أخيرة', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final alignment = RecitationEngine.approximateForcedAlignment(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'الله'],
      );
      expect(alignment.matchedTokenIndices, [0, 1]);
      expect(alignment.lastWordPartial, isFalse);
    });

    test('آخر كلمة بادئة منتصف نطق تُعلَّم جزئية', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final alignment = RecitationEngine.approximateForcedAlignment(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'ال'],
      );
      expect(alignment.matchedTokenIndices, [0, 1]);
      expect(alignment.lastWordPartial, isTrue);
    });

    test('كلمة غير مطابقة توقف المحاذاة عند موضعها', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final alignment = RecitationEngine.approximateForcedAlignment(
        tokens: tokens,
        startIndex: 0,
        spokenWords: ['بسم', 'غير'],
      );
      expect(alignment.matchedTokenIndices, [0]);
      expect(alignment.lastWordPartial, isFalse);
    });
  });

  group('4) Edit Distance — ليفنشتاين للاستبدال القريب والبعيد', () {
    test('مسافة الكلمة المطابقة صفر', () {
      expect(RecitationEngine.levenshteinDistance('بسم', 'بسم'), 0);
      expect(
        RecitationEngine.levenshteinDistance('الْحَمْدُ', 'الحمد'),
        0,
      );
    });

    test('استبدال حرف واحد مسافته 1', () {
      expect(
        RecitationEngine.levenshteinDistance('الظالمين', 'العالمين'),
        1,
      );
    });

    test('كلمة مختلفة تماماً مسافتها أكبر من 2', () {
      expect(
        RecitationEngine.levenshteinDistance('الجنة', 'العالمين'),
        greaterThan(2),
      );
    });

    test('نتيجة الاستبدال تحمل المسافة وتعلَّم القريب منها', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final step = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 7,
        spokenWords: ['الظالمين'],
      );
      expect(step.matched, isFalse);
      expect(step.errorType, RecitationErrorType.substituted);
      expect(step.results.length, 1);
      final result = step.results.first;
      expect(result.isSubstituted, isTrue);
      expect(result.editDistance, 1);
      expect(result.isCloseSubstitution, isTrue);
    });

    test('الاستبدال البعيد لا يُعلَّم قريباً', () {
      final tokens = RecitationEngine.buildTokens([_ayah1, _ayah2]);
      final step = RecitationEngine.matchNextWord(
        tokens: tokens,
        currentWordIndex: 7,
        spokenWords: ['الجنة'],
      );
      final result = step.results.first;
      expect(result.isSubstituted, isTrue);
      expect(result.editDistance, greaterThan(2));
      expect(result.isCloseSubstitution, isFalse);
    });

    test('المسافة تُسجَّل في نموذج الخطأ وتُحفظ JSON', () {
      final mistake = HifzMistake(
        id: '1_2_7',
        surahId: 1,
        surahName: 'الفاتحة',
        ayahNumber: 2,
        page: 1,
        wordIndex: 7,
        wordText: 'العالمين',
        timestamp: DateTime(2026, 12, 9),
        type: HifzMistakeType.substituted,
        spokenText: 'الظالمين',
        editDistance: 1,
      );
      final restored = HifzMistake.fromJson(mistake.toJson());
      expect(restored.editDistance, 1);
      expect(restored.spokenText, 'الظالمين');
      // سجلات قديمة بلا الحقل: null دون كسر.
      final legacy = HifzMistake.fromJson({
        'id': 'x',
        'surahId': 1,
        'surahName': 'الفاتحة',
        'ayahNumber': 2,
        'page': 1,
        'wordIndex': 0,
        'wordText': 'الحمد',
        'timestamp': '2026-12-09T00:00:00.000',
        'type': 'substituted',
      });
      expect(legacy.editDistance, isNull);
    });
  });

  group('5) Tajweed Analysis — بداية واقعية: قواعد نصية وزمنية', () {
    test('مد قصير (<500ms) يُنبَّه، ومد كافٍ لا يُنبَّه', () {
      expect(
        RecitationEngine.tajweedTimingNote(
          rawWord: 'آمَنَ',
          hold: const Duration(milliseconds: 200),
        ),
        contains('المد'),
      );
      expect(
        RecitationEngine.tajweedTimingNote(
          rawWord: 'آمَنَ',
          hold: const Duration(milliseconds: 1200),
        ),
        isNull,
      );
    });

    test('غنة مشددة قصيرة (<300ms) تُنبَّه، وكافية لا تُنبَّه', () {
      expect(
        RecitationEngine.tajweedTimingNote(
          rawWord: 'إِنَّ',
          hold: const Duration(milliseconds: 100),
        ),
        contains('الغنة'),
      );
      expect(
        RecitationEngine.tajweedTimingNote(
          rawWord: 'إِنَّ',
          hold: const Duration(milliseconds: 800),
        ),
        isNull,
      );
    });

    test('كلمة بلا مد ولا غنة لا ملاحظة لها مهما قصرت', () {
      expect(
        RecitationEngine.tajweedTimingNote(
          rawWord: 'بسم',
          hold: const Duration(milliseconds: 50),
        ),
        isNull,
      );
    });
  });

  group('تكامل الجلسة: matchNextWord + مسافة ليفنشتاين في السجل', () {
    late RecordingFakeRecognizer fake;
    late TasmeeSessionController controller;
    late List<RecitationWordResult> loggedMistakes;

    Future<void> startController() async {
      fake = RecordingFakeRecognizer();
      final listener = TasmeeListener(
        recognizer: fake,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      loggedMistakes = [];
      controller = TasmeeSessionController(
        listener: listener,
        startRecording: ({required int surahNumber}) async => null,
        stopRecording: () async => null,
        onMistake: ({
          required RecitationWordResult result,
          required String audioPath,
          required String surahName,
        }) async {
          loggedMistakes.add(result);
        },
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
      await _settle();
    }

    test('استبدال قريب يصل إلى السجل بمسافة 1 ويُعلَّم قريباً', () async {
      await startController();
      fake.emitResult('بسم الله الرحمن الرحيم', 0.9, true);
      await _settle();
      fake.emitResult('الحمد لله رب الظالمين', 0.9, true);
      await _settle();

      expect(controller.substitutedCount, 1);
      expect(controller.sessionMistakes.length, 1);
      final mistake = controller.sessionMistakes.first;
      expect(mistake.editDistance, 1);
      expect(mistake.isCloseSubstitution, isTrue);
      expect(loggedMistakes.length, 1);
      expect(loggedMistakes.first.editDistance, 1);
    });

    test('استبدال بعيد يصل إلى السجل بمسافة أكبر من 2', () async {
      await startController();
      fake.emitResult('بسم الله الرحمن الرحيم', 0.9, true);
      await _settle();
      fake.emitResult('الحمد لله رب الجنة', 0.9, true);
      await _settle();

      expect(controller.substitutedCount, 1);
      final mistake = controller.sessionMistakes.first;
      expect(mistake.editDistance, greaterThan(2));
      expect(mistake.isCloseSubstitution, isFalse);
    });
  });
}
