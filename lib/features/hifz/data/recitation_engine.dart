import 'arabic_normalizer.dart';
import '../../quran/domain/quran_models.dart';

/// نوع خطأ التسميع عند مقارنة الكلام المنطوق بالنص المتوقع.
///
/// القيم عربية الواجهة عبر [RecitationErrorType.label].
enum RecitationErrorType {
  /// نُطقت كلمة مختلفة مكان الكلمة المتوقعة.
  substituted,

  /// قفز القارئ فوق الكلمة المتوقعة إلى كلمة لاحقة.
  skipped,

  /// كلمة زائدة لا وجود لها في الموضع المتوقع.
  extra;

  String get label {
    switch (this) {
      case RecitationErrorType.substituted:
        return 'كلمة مبدّلة';
      case RecitationErrorType.skipped:
        return 'كلمة متخطاة';
      case RecitationErrorType.extra:
        return 'كلمة زائدة';
    }
  }
}

/// كلمة واحدة متوقعة من النص القرآني أثناء التسميع.
class RecitationToken {
  const RecitationToken({
    required this.ayah,
    required this.wordIndexInAyah,
    required this.rawWord,
    required this.normalizedWord,
  });

  final Ayah ayah;
  final int wordIndexInAyah;
  final String rawWord;
  final String normalizedWord;

  int get surahNumber => ayah.surahNumber;
  int get ayahNumber => ayah.numberInSurah;
  int get page => ayah.page;
  int get juz => ayah.juz;

  String get key => '${ayah.number}_$wordIndexInAyah';
}

/// نتيجة مطابقة كلمة متوقعة واحدة.
class RecitationWordResult {
  const RecitationWordResult({
    required this.token,
    required this.isCorrect,
    this.errorType,
    this.spokenWord,
    this.tajweedNote,
    this.uncertain = false,
  });

  final RecitationToken token;

  /// true عندما نُطقت الكلمة مطابقة للنص.
  final bool isCorrect;

  /// نوع الخطأ إن وجد، وnull عند النطق الصحيح.
  final RecitationErrorType? errorType;

  /// الكلمة كما سمعها التعرف الصوتي (من دون تشكيل) عند الخطأ.
  final String? spokenWord;

  /// ملاحظة تجويد آلية متعلقة بالكلمة، أو null.
  final String? tajweedNote;

  /// true عندما كان الخطأ مبنياً على نتيجة تعرف صوتي منخفضة الثقة:
  /// خطأ «غير مؤكد» يجب ألا يُسجَّل نهائياً في «أخطائي» قبل إعادة
  /// قراءة الكلمة، بل يُعرض للمستخدم ليُعيدها.
  final bool uncertain;

  bool get isSkipped => errorType == RecitationErrorType.skipped;
  bool get isSubstituted => errorType == RecitationErrorType.substituted;
}

/// نتيجة محاذاة دفعة كلام منطوق مع الكلمات المتوقعة.
class RecitationAlignment {
  const RecitationAlignment({
    required this.results,
    required this.nextIndex,
    required this.extraSpokenWords,
  });

  /// نتيجة كل كلمة متوقعة تمت معالجتها في هذه الدفعة
  /// (صحيحة أو متخطاة أو مبدّلة)، بالترتيب.
  final List<RecitationWordResult> results;

  /// مؤشر أول كلمة متوقعة لم تُحسم بعد.
  final int nextIndex;

  /// كلمات منطوقة زائدة لم تطابق أي كلمة متوقعة.
  final List<String> extraSpokenWords;

  int get correctCount => results.where((r) => r.isCorrect).length;
  int get skippedCount =>
      results.where((r) => r.errorType == RecitationErrorType.skipped).length;
  int get substitutedCount => results
      .where((r) => r.errorType == RecitationErrorType.substituted)
      .length;

  /// عدد نتائج الخطأ غير المؤكدة (ثقة تعرف منخفضة) في هذه الدفعة.
  int get uncertainCount => results.where((r) => r.uncertain).length;
}

/// محرك تسميع خالص (Pure Dart) بلا اعتماد على Flutter.
///
/// يقارن الكلمات المنطوقة — بعد تطبيعها عبر [ArabicNormalizer] — مع
/// الكلمات المتوقعة بالترتيب، ويكشف الكلمات الصحيحة والمتخطاة والمبدّلة.
/// يُبنى على القاعدة نفسها المستخدمة في شاشة المصحف، لكن بمنطق قابل
/// للاختبار خارج الواجهة، ويعمل على نطاق سورة أو جزء أو آيات لا على
/// صفحة واحدة فقط.
///
/// قيد معروف: دقة النتيجة تعتمد كلياً على دقة التعرف الصوتي في الجهاز
/// (speech_to_text) وعلى وضوح النطق؛ فالكلمة التي يسمعها الجهاز خطأً
/// قد تُسجَّل خطأً وهي صحيحة، والعكس.
class RecitationEngine {
  RecitationEngine._();

  /// عدد الكلمات اللاحقة التي يُبحث فيها عند القفز فوق كلمة.
  /// وُسّعت من 3 إلى 5 لأن التعرف الصوتي قد يسمع كلمتين معاً أو
  /// يتأخر جزءاً من الثانية، فيقفز القارئ ظاهرياً فوق كلمات صحيحة.
  static const int lookaheadWindow = 5;

  /// أدنى ثقة تعرف صوتي تُقبل نتيجتها كخطأ نهائي.
  /// أقل من ذلك يُعامل الخطأ «غير مؤكد» ويُطلب إعادة القراءة.
  static const double minConfidence = 0.45;

  /// إخلاء مسؤولية موحّد لملاحظات التجويد الآلية.
  static const String tajweedDisclaimer =
      'ملاحظات التجويد آلية وتقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن.';

  /// هل تكفي ثقة نتيجة التعرف الصوتي هذه لاعتمادها؟
  ///
  /// - ثقة null تعني أن المنصة لا تبلّغ عن الثقة أصلاً: تُقبل النتيجة
  ///   (السلوك القديم)، لأن رفضها كان سيوقف التسميع على تلك الأجهزة.
  /// - ثقة >= [minConfidence] تُقبل.
  /// - ثقة أقل تُقبل فقط إن كانت النتيجة نهائية (final)؛ أما النتائج
  ///   الجزئية منخفضة الثقة فتُرفض وتُعاد قراءتها.
  static bool isConfidentEnough(double? confidence, {required bool isFinal}) {
    if (confidence == null) return true;
    if (confidence >= minConfidence) return true;
    return isFinal;
  }

  /// يبني قائمة الكلمات المتوقعة من آيات مختارة بالترتيب.
  static List<RecitationToken> buildTokens(List<Ayah> ayahs) {
    final tokens = <RecitationToken>[];
    for (final ayah in ayahs) {
      final words = ayah.text.trim().split(RegExp(r'\s+'));
      for (var i = 0; i < words.length; i++) {
        final raw = words[i].trim();
        if (raw.isEmpty) continue;
        tokens.add(RecitationToken(
          ayah: ayah,
          wordIndexInAyah: i,
          rawWord: raw,
          normalizedWord: ArabicNormalizer.normalize(raw),
        ));
      }
    }
    return tokens;
  }

  /// يطبّع نصاً منطوقاً كاملاً إلى كلمات مقارنة.
  static List<String> normalizeSpoken(String recognizedText) {
    return ArabicNormalizer.normalize(recognizedText)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
  }

  /// مطابقة كلمة منطوقة مع كلمة متوقعة بعد التطبيع.
  ///
  /// نفس قواعد المطابقة المتساهلة في شاشة المصحف: تطابق تام، أو احتواء
  /// (للكلمات الطويلة)، أو اختلاف بادئة «ال»، أو بادئة «و/ف/ب/ل».
  static bool wordsMatch(String spoken, String expected) {
    if (spoken == expected) return true;
    if (spoken.isEmpty || expected.isEmpty) return false;

    if (spoken.length >= 3 && expected.length >= 3) {
      if (spoken.contains(expected) || expected.contains(spoken)) {
        return true;
      }
    }

    final spokenNoAl =
        spoken.startsWith('ال') ? spoken.substring(2) : spoken;
    final expectedNoAl =
        expected.startsWith('ال') ? expected.substring(2) : expected;
    if (spokenNoAl.isNotEmpty &&
        (spokenNoAl == expectedNoAl ||
            spokenNoAl == expected ||
            spoken == expectedNoAl)) {
      return true;
    }

    const prefixes = ['و', 'ف', 'ب', 'ل'];
    final spokenClean = prefixes.any((p) => spoken.startsWith(p))
        ? spoken.substring(1)
        : spoken;
    final expectedClean = prefixes.any((p) => expected.startsWith(p))
        ? expected.substring(1)
        : expected;
    if (spokenClean.isNotEmpty &&
        (spokenClean == expectedClean ||
            spokenClean == expected ||
            spoken == expectedClean)) {
      return true;
    }

    // Fallback alif-insensitive: Uthmani spelling and everyday spelling
    // disagree about some long vowels — e.g. the dagger alif in
    // الرَّحْمَٰنِ is pronounced but standard writing omits its alif
    // ("الرحمن"), while ٱلْعَٰلَمِينَ keeps it ("العالمين"). Comparing
    // with all alifs removed treats both spellings as the same word.
    // Requires at least 2 letters left, so it cannot match everything.
    final spokenNoAlef = spoken.replaceAll('ا', '');
    final expectedNoAlef = expected.replaceAll('ا', '');
    if (spokenNoAlef.length >= 2 && spokenNoAlef == expectedNoAlef) {
      return true;
    }

    return false;
  }

  /// يحاذي دفعة كلمات منطوقة مع الكلمات المتوقعة ابتداءً من [startIndex].
  ///
  /// - الكلمة المنطوقة التي تطابق الكلمة المتوقعة الحالية تُحسب صحيحة.
  /// - إن طابقت كلمة لاحقة ضمن نافذة البحث، تُحسب الكلمات بينهما متخطاة.
  /// - إن لم تطابق أي كلمة ضمن النافذة، تُحسب الكلمة الحالية مبدّلة
  ///   بالكلمة المنطوقة، ويُستهلك لفظ واحد.
  /// - الكلمات المنطوقة المتبقية بعد نهاية النطاق تُعاد في
  ///   [RecitationAlignment.extraSpokenWords].
  static RecitationAlignment align({
    required List<RecitationToken> tokens,
    required int startIndex,
    required List<String> spokenWords,
    double? confidence,
    bool isFinal = true,
  }) {
    // ثقة منخفضة: الكلمات المبدّلة تُعلَّم «غير مؤكدة» فلا تُسجَّل
    // نهائياً قبل إعادة القراءة (انظر isConfidentEnough).
    final uncertain =
        confidence != null && confidence < minConfidence && !isFinal;
    final results = <RecitationWordResult>[];
    final extra = <String>[];
    var cursor = startIndex.clamp(0, tokens.length);
    var spokenIndex = 0;

    while (cursor < tokens.length && spokenIndex < spokenWords.length) {
      final spoken = spokenWords[spokenIndex];

      // ابحث عن الكلمة المنطوقة في الكلمة الحالية والكلمات اللاحقة.
      var matchOffset = -1;
      final windowEnd = (cursor + lookaheadWindow).clamp(0, tokens.length);
      for (var offset = 0; offset < windowEnd - cursor; offset++) {
        if (wordsMatch(spoken, tokens[cursor + offset].normalizedWord)) {
          matchOffset = offset;
          break;
        }
      }

      if (matchOffset == 0) {
        results.add(_correct(tokens[cursor]));
        cursor++;
        spokenIndex++;
      } else if (matchOffset > 0) {
        // قفز القارئ: الكلمات الوسيطة متخطاة.
        for (var i = 0; i < matchOffset; i++) {
          results.add(_error(
            tokens[cursor + i],
            RecitationErrorType.skipped,
            spokenWord: null,
          ));
        }
        cursor += matchOffset;
        results.add(_correct(tokens[cursor]));
        cursor++;
        spokenIndex++;
      } else {
        // لا تطابق ضمن النافذة: الكلمة الحالية مبدّلة.
        results.add(_error(
          tokens[cursor],
          RecitationErrorType.substituted,
          spokenWord: spoken,
          uncertain: uncertain,
        ));
        cursor++;
        spokenIndex++;
      }
    }

    if (spokenIndex < spokenWords.length) {
      extra.addAll(spokenWords.sublist(spokenIndex));
    }

    return RecitationAlignment(
      results: results,
      nextIndex: cursor,
      extraSpokenWords: extra,
    );
  }

  static RecitationWordResult _correct(RecitationToken token) {
    return RecitationWordResult(
      token: token,
      isCorrect: true,
      tajweedNote: tajweedNoteForWord(token.rawWord),
    );
  }

  static RecitationWordResult _error(
    RecitationToken token,
    RecitationErrorType type, {
    String? spokenWord,
    bool uncertain = false,
  }) {
    return RecitationWordResult(
      token: token,
      isCorrect: false,
      errorType: type,
      spokenWord: spokenWord,
      tajweedNote: tajweedNoteForWord(token.rawWord),
      uncertain: uncertain,
    );
  }

  /// ملاحظات تجويد آلية مبسطة لكلمة واحدة، أو null.
  ///
  /// استدلال حرفي محلي فقط من النص نفسه (دون أي بيانات خارجية):
  /// الإقلاب، الإدغام، الإخفاء، الغنة المشددة، القلقلة، المد.
  /// كلها تقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن
  /// (انظر [tajweedDisclaimer]).
  ///
  /// ملاحظة عن البيانات: ملف assets/data/tajweed.json ليس ملف قواعد
  /// تجويد، بل نسخة ثانية من نص القرآن بإملاء مختلف، لذلك لا تُقرأ
  /// منه قواعد؛ القواعد هنا مستنتجة من حروف الكلمة نفسها ومن الكلمة
  /// التالية عند الحاجة (نون ساكنة أو تنوين في آخر الكلمة).
  ///
  /// [nextWord] كلمة الآية التالية (بالنص الأصلي مع التشكيل) لالتقاط
  /// أحكام النون الساكنة والتنوين عبر حدود الكلمات، مثل «مِنْ قَبْلُ»
  /// و«مَنْ يَقُولُ».
  static String? tajweedNoteForWord(String rawWord, {String? nextWord}) {
    final notes = tajweedNotesForWord(rawWord, nextWord: nextWord);
    if (notes.isEmpty) return null;
    return notes.join(' — ');
  }

  /// كل ملاحظات التجويد المنطبقة على الكلمة (قد تكون أكثر من واحدة).
  static List<String> tajweedNotesForWord(
    String rawWord, {
    String? nextWord,
  }) {
    final notes = <String>[];
    if (rawWord.isEmpty) return notes;

    // الإقلاب: نون ساكنة أو تنوين قبل باء — وعلامته الميم الصغيرة ۢ
    // في الرسم العثماني (مثل أَنْۢبِئْهُم)، أو نْ/تنوين + ب في الكلمة.
    if (rawWord.contains('ۢ') ||
        rawWord.contains('نْب') ||
        rawWord.contains('نْ ب') ||
        _startsWithBa(nextWord) && _endsWithNunOrTanwin(rawWord)) {
      notes.add(
          'إقلاب: تُقلب النون الساكنة أو التنوين ميماً مخفاة بغنة عند الباء.');
    }

    // الإدغام: نون ساكنة أو تنوين قبل حرف من «يرملون».
    if (_hasNunRule(rawWord, nextWord, const {
      'ي', 'ر', 'م', 'ل', 'و', 'ن',
    })) {
      notes.add(
          'إدغام: تُدغم النون الساكنة أو التنوين في حرف من «يرملون» (بغنة مع ي/ن/م/و، وبلا غنة مع ل/ر).');
    }

    // الإخفاء الحقيقي: نون ساكنة أو تنوين قبل حرف من حروف الإخفاء
    // الخمسة عشر (ص ذ ث ك ج ش ق س د ط ز ف ت ض ظ).
    if (_hasNunRule(rawWord, nextWord, const {
      'ص', 'ذ', 'ث', 'ك', 'ج', 'ش', 'ق', 'س', 'د', 'ط', 'ز', 'ف', 'ت',
      'ض', 'ظ',
    })) {
      notes.add(
          'إخفاء حقيقي: تُخفى النون الساكنة أو التنوين بغنة عند الحرف التالي.');
    }

    // الغنة المشددة: نون أو ميم مشددة.
    if (rawWord.contains('نّ') || rawWord.contains('مّ')) {
      notes.add('غنة مشددة: غُنّ بمقدار حركتين عند النون أو الميم المشددة.');
    }

    // القلقلة: حرف من «قطب جد» ساكن.
    const qalqalah = ['قْ', 'طْ', 'بْ', 'جْ', 'دْ'];
    for (final letter in qalqalah) {
      if (rawWord.contains(letter)) {
        notes.add('قلقلة: اضطراب الصوت عند الحرف الساكن من «قطب جد».');
        break;
      }
    }

    // المد: ألف خنجرية أو مدة أو همزة بعد حرف مد.
    if (rawWord.contains('ٓ') || rawWord.contains('ٰ') || rawWord.contains('آ')) {
      notes.add('مد: أطل الصوت بحرف المد عند ملاقاة همز أو سكون.');
    }
    return notes;
  }

  /// هل تنتهي الكلمة بنون ساكنة (نْ) أو تنوين (ً ٌ ٍ، ومنها ًا)؟
  static bool _endsWithNunOrTanwin(String word) {
    final w = word.trim();
    return w.endsWith('نْ') ||
        w.endsWith('ً') ||
        w.endsWith('ٌ') ||
        w.endsWith('ٍ') ||
        w.endsWith('ًا');
  }

  static bool _startsWithBa(String? nextWord) {
    if (nextWord == null) return false;
    final w = nextWord.trim();
    return w.startsWith('ب');
  }

  /// نون ساكنة أو تنوين متبوعة داخل الكلمة نفسها أو في أول الكلمة
  /// التالية بحرف من مجموعة [letters].
  static bool _hasNunRule(
    String word,
    String? nextWord,
    Set<String> letters,
  ) {
    // داخل الكلمة: نْ + حرف، أو تنوين + حرف.
    for (final letter in letters) {
      if (word.contains('نْ$letter') ||
          word.contains('ً$letter') ||
          word.contains('ٌ$letter') ||
          word.contains('ٍ$letter')) {
        return true;
      }
    }
    // عبر حدود الكلمات: آخر الكلمة نون ساكنة/تنوين، وأول التالية حرف.
    if (nextWord != null &&
        nextWord.trim().isNotEmpty &&
        _endsWithNunOrTanwin(word) &&
        letters.contains(nextWord.trim()[0])) {
      return true;
    }
    return false;
  }
}
