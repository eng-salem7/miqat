import 'arabic_normalizer.dart';
import '../../quran/domain/quran_models.dart';

/// نوع خطأ التسميع عند مقارنة الكلام المنطوق بالنص المتوقع.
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
    this.editDistance,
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

  /// مسافة ليفنشتاين (Edit Distance) بين الكلمة المنطوقة
  /// والكلمة المتوقعة بعد التطبيع — للكلمات المبدّلة فقط،
  /// وnull لغيرها. تميّز الاستبدال القريب (خطأ سماع محتمل
  /// من محرك التعرف، مسافة 1–2) عن كلمة مختلفة تماماً
  /// (مسافة أكبر). تُسجَّل مع الخطأ في «أخطائي».
  final int? editDistance;

  /// استبدال قريب النطق (مسافة ليفنشتاين 1–2): غالباً خطأ
  /// سماع من محرك التعرف لا خطأ تلاوة حقيقي — يُعرض
  /// للمستخدم كاحتمال، ولا يغيّر احتساب الخطأ.
  bool get isCloseSubstitution =>
      errorType == RecitationErrorType.substituted &&
      editDistance != null &&
      editDistance! <= 2;

  /// نسخة جديدة مع تعديل ملاحظة التجويد فقط (لدمج ملاحظة
  /// زمنية — طول مد أو غنة — مع الملاحظة النصية عند التسجيل).
  RecitationWordResult copyWith({String? tajweedNote}) {
    return RecitationWordResult(
      token: token,
      isCorrect: isCorrect,
      errorType: errorType,
      spokenWord: spokenWord,
      tajweedNote: tajweedNote ?? this.tajweedNote,
      uncertain: uncertain,
      editDistance: editDistance,
    );
  }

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

/// نتيجة المتابعة الحية (النتائج الجزئية): كم كلمة متوقعة
/// سُمعت حتى الآن من موضع البدء، دون حسم أي خطأ.
/// النتائج الجزئية تراكمية داخل المقطع الواحد، فيُعاد حسابها
/// من آخر مؤشر مؤكد في كل مرة، فلا يُحتسب شيء مرتين.
class LiveFollow {
  const LiveFollow({required this.matchedCount, required this.complete});

  /// عدد الكلمات المتوقعة المطابقة من موضع البدء.
  final int matchedCount;

  /// true إن كانت آخر كلمة مطابقة كاملة (وليست بادئة منتصف نطق).
  final bool complete;
}

/// نتيجة المحاذاة القسرية التقريبية لنتيجة جزئية: مؤشرات
/// الكلمات المتوقعة التي سُمعت حتى الآن بالترتيب، وما إن
/// كانت آخر كلمة ما زالت تُنطق (بادئة فقط).
///
/// تقريبية فقط: مبنية على النتائج الجزئية وترتيب الكلمات،
/// بلا أزمنة حقيقية لبداية/نهاية كل كلمة. لا تُستخدم
/// لقياس دقيق — انظر [RecitationEngine.followPartial].
class ApproximateAlignment {
  const ApproximateAlignment({
    required this.matchedTokenIndices,
    required this.lastWordPartial,
  });

  /// مؤشرات الكلمات المطابقة في قائمة الكلمات المتوقعة.
  final List<int> matchedTokenIndices;

  /// true إن كانت آخر كلمة مطابقة بادئة منتصف نطق فقط.
  final bool lastWordPartial;
}

/// نتيجة متابعة كلمة واحدة — كما وصفها تصميم التسميع
/// الأوفلاين (بأسلوب مسبار القرآن): `matchNextWord`.
class MatchNextWordResult {
  const MatchNextWordResult({
    required this.matched,
    required this.nextIndex,
    this.errorType,
    this.spokenWord,
    this.results = const <RecitationWordResult>[],
  });

  /// true عندما طابقت الكلمة المنطوقة الكلمة الحالية.
  final bool matched;

  /// مؤشر أول كلمة متوقعة لم تُحسم بعد (currentWordIndex + 1
  /// عند المطابقة أو عند الخطأ المبدَّل، وأبعد عند التخطي).
  final int nextIndex;

  /// نوع الخطأ عند عدم المطابقة (مبدّلة أو متخطاة)، أو null
  /// عند المطابقة أو عند غياب كلام منطوق أصلاً.
  final RecitationErrorType? errorType;

  /// الكلمة المنطوقة كما طُبّعت، أو null عند غيابها.
  final String? spokenWord;

  /// نتائج المحاذاة التفصيلية لهذه الخطوة (صحيحة أو متخطاة
  /// أو مبدّلة بالترتيب) — ليطبّقها المتصل (تثبيت الكلمات،
  /// تسجيل الأخطاء مع مسافة ليفنشتاين) دون إعادة المحاذاة.
  final List<RecitationWordResult> results;
}

/// محرك تسميع خالص (Pure Dart) بلا اعتماد على Flutter.
///
/// يقارن الكلمات المنطوقة — بعد تطبيعها عبر [ArabicNormalizer] — مع
/// الكلمات المتوقعة بالترتيب، ويكشف الكلمات الصحيحة والمتخطاة
/// والمبدّلة. يعمل على نطاق سورة أو جزء أو آيات.
///
/// قيد معروف: دقة النتيجة تعتمد كلياً على دقة التعرف الصوتي في الجهاز
/// وعلى وضوح النطق؛ فالكلمة التي يسمعها الجهاز خطأً قد تُسجَّل خطأً
/// وهي صحيحة، والعكس.
class RecitationEngine {
  RecitationEngine._();

  /// عدد الكلمات اللاحقة التي يُبحث فيها عند القفز فوق كلمة.
  static const int lookaheadWindow = 5;

  /// أدنى ثقة تعرف صوتي تُقبل نتيجتها كخطأ نهائي.
  /// أقل من ذلك يُعامل الخطأ «غير مؤكد» ويُطلب إعادة القراءة.
  static const double minConfidence = 0.45;

  /// إخلاء مسؤولية موحّد لملاحظات التجويد الآلية.
  static const String tajweedDisclaimer =
      'ملاحظات التجويد آلية وتقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن.';

  /// هل تكفي ثقة نتيجة التعرف الصوتي هذه لاعتمادها؟
  ///
  /// - ثقة null تعني أن المنصة لا تبلّغ عن الثقة أصلاً: تُقبل النتيجة.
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
        // علامات الوقف المنفصلة (ۛ ۖ...) ليست كلمات منطوقة:
        // تطبيعها فارغ، فلا تُحسب كلمة متوقعة أبداً.
        if (ArabicNormalizer.normalize(raw).isEmpty) continue;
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

  /// أسماء الحروف كما ينطقها القارئ ويسمعها التعرف الصوتي:
  /// الحروف المقطعة تُقرأ بأسمائها (الم = ألف لام ميم،
  /// حم = حا ميم، يس = يا سين، كهيعص = كاف ها يا عين صاد)،
  /// فلا يخرج من التعرف «الم» بل «ألف لام ميم». هذه الخريطة
  /// تعيد اسم كل حرف إلى حرفه لدمجها ومقارنتها بالنص.
  static const Map<String, String> letterNames = {
    'الف': 'ا', 'لام': 'ل', 'ميم': 'م', 'حا': 'ح', 'حاء': 'ح',
    'يا': 'ي', 'ياء': 'ي', 'سين': 'س', 'طا': 'ط', 'طاء': 'ط',
    'ها': 'ه', 'هاء': 'ه', 'كاف': 'ك', 'عين': 'ع', 'صاد': 'ص',
    'قاف': 'ق', 'نون': 'ن', 'را': 'ر', 'راء': 'ر', 'با': 'ب',
    'باء': 'ب', 'تا': 'ت', 'تاء': 'ت', 'ثا': 'ث', 'ثاء': 'ث',
    'جيم': 'ج', 'خا': 'خ', 'خاء': 'خ', 'دال': 'د', 'ذال': 'ذ',
    'زاي': 'ز', 'شين': 'ش', 'ضاد': 'ض', 'ظا': 'ظ', 'ظاء': 'ظ',
    'غين': 'غ', 'فا': 'ف', 'فاء': 'ف', 'واو': 'و',
  };

  /// صور ملتصقة يخرجها التعرف أحياناً للحروف المقطعة ككلمة
  /// واحدة ممدودة (حاميم، ياسين، طاها...) تُعاد إلى رسمها.
  static const Map<String, String> joinedMuqattaat = {
    'حاميم': 'حم', 'ياسين': 'يس', 'طاها': 'طه', 'طاسين': 'طس',
    'الفلامميم': 'الم', 'الفلامرا': 'الر', 'الفلامراء': 'الر',
    'الفلامميمصاد': 'المص', 'الفلامميمرا': 'المر',
    'كافهاياعينصاد': 'كهيعص', 'عينسينقاف': 'عسق',
    'طاسينميم': 'طسم',
  };

  /// يدمج تتابع أسماء الحروف المنطوقة في كلمة حروف واحدة:
  /// «الف لام ميم» -> «الم»، «حا ميم» -> «حم»،
  /// «كاف ها يا عين صاد» -> «كهيعص». يُدمج التتابع من اسمين
  /// فأكثر فقط، فلا تتأثر كلمة مفردة مثل «يا» في «يا أيها».
  static List<String> collapseLetterNames(List<String> words) {
    final out = <String>[];
    var i = 0;
    while (i < words.length) {
      final joined = joinedMuqattaat[words[i]];
      if (joined != null) {
        out.add(joined);
        i++;
        continue;
      }
      if (letterNames.containsKey(words[i])) {
        var j = i;
        final letters = StringBuffer();
        while (j < words.length && letterNames.containsKey(words[j])) {
          letters.write(letterNames[words[j]]);
          j++;
        }
        if (j - i >= 2) {
          out.add(letters.toString());
          i = j;
          continue;
        }
      }
      out.add(words[i]);
      i++;
    }
    return out;
  }

  /// يطبّع نصاً منطوقاً كاملاً إلى كلمات مقارنة، مع دمج
  /// أسماء الحروف المقطعة (ألف لام ميم -> الم).
  static List<String> normalizeSpoken(String recognizedText) {
    return collapseLetterNames(
      ArabicNormalizer.normalize(recognizedText)
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList(),
    );
  }

  /// متابعة كلمة واحدة — `matchNextWord` من تصميم التسميع
  /// الأوفلاين (بأسلوب مسبار القرآن):
  /// - الكلمة المنطوقة الأولى (بعد [normalizeArabicText])
  ///   تطابق الكلمة الحالية [currentWordIndex] -> تُكشف الكلمة
  ///   ويتقدم المؤشر (`nextIndex = currentWordIndex + 1`).
  /// - تطابق كلمة لاحقة ضمن نافذة البحث -> الكلمات الوسيطة
  ///   متخطاة ويتقدم المؤشر إلى ما بعد الكلمة المطابقة.
  /// - لا تطابق -> الكلمة الحالية مبدّلة بالمنطوقة، ويتقدم
  ///   المؤشر كلمة واحدة (كما في [align] لدفعة من كلمة واحدة).
  /// - لا كلام منطوق أصلاً -> لا تقدم ولا خطأ.
  /// التنفيذ عبر [align] بدفعة من كلمة واحدة، فتبقى قواعد
  /// المطابقة والتخطي والتبديل واحدة في كل المسارات.
  static MatchNextWordResult matchNextWord({
    required List<RecitationToken> tokens,
    required int currentWordIndex,
    required List<String> spokenWords,
  }) {
    final spoken = spokenWords
        .map(ArabicNormalizer.normalizeArabicText)
        .where((w) => w.isNotEmpty)
        .toList();
    if (tokens.isEmpty ||
        currentWordIndex < 0 ||
        currentWordIndex >= tokens.length ||
        spoken.isEmpty) {
      return MatchNextWordResult(
        matched: false,
        nextIndex: currentWordIndex.clamp(0, tokens.length),
      );
    }
    final alignment = align(
      tokens: tokens,
      startIndex: currentWordIndex,
      spokenWords: spoken.sublist(0, 1),
    );
    if (alignment.results.isEmpty) {
      return MatchNextWordResult(
        matched: false,
        nextIndex: currentWordIndex,
        spokenWord: spoken.first,
      );
    }
    final first = alignment.results.first;
    if (first.isCorrect && alignment.results.length == 1) {
      return MatchNextWordResult(
        matched: true,
        nextIndex: alignment.nextIndex,
        spokenWord: spoken.first,
        results: alignment.results,
      );
    }
    final errorType = alignment.results.any(
            (r) => r.errorType == RecitationErrorType.skipped)
        ? RecitationErrorType.skipped
        : RecitationErrorType.substituted;
    return MatchNextWordResult(
      matched: false,
      nextIndex: alignment.nextIndex,
      errorType: errorType,
      spokenWord: spoken.first,
      results: alignment.results,
    );
  }

  /// مسافة ليفنشتاين (Levenshtein / Edit Distance) بين كلمتين
  /// بعد تطبيعهما عبر [normalizeArabicText]: عدد عمليات
  /// الإدراج/الحذف/الاستبدال الأدنى لتحويل إحداهما إلى الأخرى.
  /// تُستخدم لتمييز الحذف والاستبدال: كلمة مبدّلة بمسافة
  /// صغيرة (1–2) قريبة النطق وغالباً خطأ سماع من محرك
  /// التعرف، وكلمة بمسافة كبيرة مختلفة تماماً. لا تُستخدم
  /// أبداً لقبول مطابقة — كلمة قريبة ليست كلمة صحيحة — بل
  /// تشخيصٌ يُسجَّل مع الخطأ فقط.
  static int levenshteinDistance(String a, String b) {
    final x = ArabicNormalizer.normalizeArabicText(a).runes.toList();
    final y = ArabicNormalizer.normalizeArabicText(b).runes.toList();
    if (x.isEmpty) return y.length;
    if (y.isEmpty) return x.length;
    var previous = List<int>.generate(y.length + 1, (j) => j);
    var current = List<int>.filled(y.length + 1, 0);
    for (var i = 1; i <= x.length; i++) {
      current[0] = i;
      for (var j = 1; j <= y.length; j++) {
        final cost = x[i - 1] == y[j - 1] ? 0 : 1;
        var best = previous[j] + 1;
        final insert = current[j - 1] + 1;
        if (insert < best) best = insert;
        final substitute = previous[j - 1] + cost;
        if (substitute < best) best = substitute;
        current[j] = best;
      }
      final temp = previous;
      previous = current;
      current = temp;
    }
    return previous[y.length];
  }

  /// مطابقة كلمة منطوقة مع كلمة متوقعة بعد التطبيع.
  ///
  /// قواعد متساهلة: تطابق تام، أو احتواء (للكلمات الطويلة)، أو
  /// اختلاف بادئة «ال»، أو بادئة «و/ف/ب/ل»، أو إسقاط الألف
  /// (لاختلاف الرسم العثماني عن الإملاء الشائع).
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

    final spokenNoAlef = spoken.replaceAll('ا', '');
    final expectedNoAlef = expected.replaceAll('ا', '');
    if (spokenNoAlef.length >= 2 && spokenNoAlef == expectedNoAlef) {
      return true;
    }

    // الحروف المقطعة المفردة بأسمائها: قاف = ق، صاد = ص،
    // نون = ن، والصورة الملتصقة الممدودة (حاميم = حم).
    if (joinedMuqattaat[spoken] == expected) return true;
    if (expected.length == 1 && letterNames[spoken] == expected) {
      return true;
    }

    // هيكل صوتي بلا مدود: التعرف الصوتي لا يتبع المدود
    // بدقة (يكتب المد أو يحذفه) ويخلط الحروف المتقاربة
    // مخرجاً (ص/س، ذ/ز، ظ/ز، ض/د، ط/ت، ق/ك، ح/ه، غ/خ،
    // ث/س). إن تساوى هيكلا الكلمتين بعد حذف حروف المد
    // (ا/و/ي) وتوحيد المتقاربات، فهي الكلمة نفسها سمعها
    // التعرف بصورة أخرى — لا كلمة مختلفة (الظالمين لا
    // تطابق العالمين بهذا الهيكل).
    final spokenSkeleton = _phoneticSkeleton(spoken);
    final expectedSkeleton = _phoneticSkeleton(expected);
    if (spokenSkeleton.length >= 3 &&
        spokenSkeleton == expectedSkeleton &&
        (spoken.length - expected.length).abs() <= 2) {
      return true;
    }

    return false;
  }

  /// هيكل الكلمة الصوتي: حذف حروف المد وتوحيد الحروف
  /// المتقاربة مخرجاً التي يخلطها التعرف الصوتي عادةً.
  static String _phoneticSkeleton(String word) {
    const confusable = {
      'ص': 'س', 'ث': 'س', 'ذ': 'ز', 'ظ': 'ز', 'ض': 'د',
      'ط': 'ت', 'ق': 'ك', 'ح': 'ه', 'غ': 'خ',
    };
    final buffer = StringBuffer();
    for (final rune in word.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == 'ا' || ch == 'و' || ch == 'ي') continue;
      buffer.write(confusable[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// مساواة صارمة للكلمات الملتصقة/المفصولة: تطابق تام أو
  /// هيكل صوتي متساوٍ مع تقارب الطول — لا احتواء متساهل،
  /// وإلا ابتلع «بسم+الله» كلمة «بسم» وحدها.
  static bool _joinedEquals(String a, String b) {
    if (a == b) return true;
    if ((a.length - b.length).abs() > 2) return false;
    final skeletonA = _phoneticSkeleton(a);
    return skeletonA.length >= 3 && skeletonA == _phoneticSkeleton(b);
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
    // ثقة منخفضة في نتيجة جزئية: الكلمات المبدّلة تُعلَّم
    // «غير مؤكدة» فلا تُسجَّل نهائياً قبل إعادة القراءة.
    final uncertain =
        confidence != null && confidence < minConfidence && !isFinal;
    final results = <RecitationWordResult>[];
    final extra = <String>[];
    var cursor = startIndex.clamp(0, tokens.length);
    var spokenIndex = 0;

    while (cursor < tokens.length && spokenIndex < spokenWords.length) {
      final spoken = spokenWords[spokenIndex];

      // تكرار الكلمة السابقة (إعادة بعد توقف/استئناف الاستماع
      // أو إعادة القارئ آخر كلمة): تُتجاوز دون خطأ.
      if (cursor > 0 &&
          wordsMatch(spoken, tokens[cursor - 1].normalizedWord) &&
          !wordsMatch(spoken, tokens[cursor].normalizedWord)) {
        spokenIndex++;
        continue;
      }

      // كلمة منطوقة واحدة ملتصقة من كلمتين متوقعتين
      // (التعرف يلصق أحياناً: «بسم الله» -> «بسملله» بصور
      // مختلفة) أو كلمتان منطوقتان لكلمة متوقعة واحدة
      // (يفصل التعرف الكلمة: «الرح من»).
      if (cursor + 1 < tokens.length &&
          _joinedEquals(
            spoken,
            tokens[cursor].normalizedWord +
                tokens[cursor + 1].normalizedWord,
          )) {
        results.add(_correct(tokens[cursor]));
        results.add(_correct(tokens[cursor + 1]));
        cursor += 2;
        spokenIndex++;
        continue;
      }
      if (spokenIndex + 1 < spokenWords.length &&
          _joinedEquals(
            spoken + spokenWords[spokenIndex + 1],
            tokens[cursor].normalizedWord,
          )) {
        results.add(_correct(tokens[cursor]));
        cursor++;
        spokenIndex += 2;
        continue;
      }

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

  /// المتابعة الحية: كم كلمة متوقعة سُمعت في النتيجة الجزئية
  /// التراكمية [spokenWords] ابتداءً من [startIndex]؟
  ///
  /// تُطابق الكلمات بالترتيب؛ وتُقبل الكلمة المنطوقة الأخيرة
  /// بادئةً للكلمة المتوقعة (نطق منتصف الكلمة). لا تحسم أي خطأ
  /// ولا تتقدم بالمؤشر — التثبيت يتم على النتيجة النهائية فقط
  /// عبر [align]، فلا يُحتسب شيء مرتين.
  ///
  /// هذه هي المحاذاة القسرية التقريبية (Forced Alignment)
  /// المتاحة الآن: النتائج الجزئية (partialResults) من محرك
  /// التعرف + ترتيب الكلمات في النص. هي محاذاة ترتيبية فقط،
  /// بلا توقيت حقيقي لكل كلمة — المحرك لا يبلّغ عن أزمنة
  /// بداية/نهاية الكلمات. المحاذاة الدقيقة بتوقيت كل كلمة
  /// تحتاج نموذجاً محلياً مثل Vosk أو Whisper لاحقاً، ولا
  /// يُدَّعى هنا دقة غير موجودة.
  static LiveFollow followPartial({
    required List<RecitationToken> tokens,
    required int startIndex,
    required List<String> spokenWords,
  }) {
    var matched = 0;
    var complete = true;
    var cursor = startIndex.clamp(0, tokens.length);
    for (var i = 0; i < spokenWords.length && cursor < tokens.length; i++) {
      final spoken = spokenWords[i];
      final expected = tokens[cursor].normalizedWord;
      if (wordsMatch(spoken, expected)) {
        matched++;
        cursor++;
        complete = true;
      } else if (i == spokenWords.length - 1 &&
          expected.length >= 2 &&
          letterNames[spoken] != null &&
          expected.startsWith(letterNames[spoken]!)) {
        // أول اسم حرف من الحروف المقطعة (قال «ألف» ولم يكمل
        // «لام ميم» بعد): سُمعت الكلمة جزئياً.
        matched++;
        complete = false;
      } else if (i == spokenWords.length - 1 &&
          expected.startsWith(spoken) &&
          spoken.length >= 2) {
        // آخر كلمة منطوقة بادئة للكلمة المتوقعة: سُمعت جزئياً.
        matched++;
        complete = false;
      } else {
        break;
      }
    }
    return LiveFollow(matchedCount: matched, complete: complete);
  }

  /// المحاذاة القسرية التقريبية لنتيجة جزئية: مؤشرات الكلمات
  /// التي سُمعت حتى الآن بالترتيب، وما إن كانت آخر كلمة ما
  /// زالت تُنطق. مبنية على [followPartial] — نتائج جزئية
  /// + ترتيب كلمات — فهي تقريبية فقط بلا أزمنة حقيقية لكل
  /// كلمة؛ المحاذاة الدقيقة بتوقيت كل كلمة تحتاج نموذجاً
  /// محلياً مثل Vosk أو Whisper لاحقاً.
  static ApproximateAlignment approximateForcedAlignment({
    required List<RecitationToken> tokens,
    required int startIndex,
    required List<String> spokenWords,
  }) {
    final follow = followPartial(
      tokens: tokens,
      startIndex: startIndex,
      spokenWords: spokenWords,
    );
    return ApproximateAlignment(
      matchedTokenIndices: List<int>.generate(
        follow.matchedCount,
        (i) => startIndex + i,
      ),
      lastWordPartial: follow.matchedCount > 0 && !follow.complete,
    );
  }

  /// ملاحظة تجويد زمنية تقديرية لكلمة واحدة، من مدة بقائها
  /// المنطوقة [hold] — المدة التقريبية بين أول سماع الكلمة
  /// في نتيجة جزئية وأول سماع الكلمة التالية (محاذاة تقريبية،
  /// لا توقيت صوتي دقيق):
  /// - مد (ألف مدية/مدة/ألف خنجرية) أُمسك أقل من 500ms:
  ///   «المد قصير».
  /// - غنة مشددة (نّ/مّ) أُمسكت أقل من 300ms: «الغنة قصيرة».
  /// - غير ذلك أو مدة غير معروفة: null (لا ملاحظة).
  ///
  /// بداية واقعية فقط: تقدير زمني من توقيت النتائج الجزئية،
  /// وليس تحليلاً صوتياً (لا قياس موجات ولا كشف مخارج)؛
  /// والعتبات متساهلة عمداً كي لا تُنبَّه تلاوة صحيحة.
  /// القياس الدقيق لطول المد والغنة يحتاج محاذاة دقيقة
  /// بتوقيت كل كلمة (Vosk/Whisper) لاحقاً.
  static String? tajweedTimingNote({
    required String rawWord,
    required Duration hold,
  }) {
    final notes = <String>[];
    final hasMadd =
        rawWord.contains('ٓ') || rawWord.contains('ٰ') || rawWord.contains('آ');
    if (hasMadd && hold < const Duration(milliseconds: 500)) {
      notes.add('المد قصير — أطل صوت المد قليلاً.');
    }
    // غنة مشددة: نون/ميم مشددة، مع احتمال حركات قصيرة بين
    // الحرف والشدة في الرسم (نَ + ّ) — لذا بالتعابير النمطية
    // لا بسلسلة «نّ» الحرفية وحدها.
    final hasGhunnah =
        RegExp(r'[نم][\u064B-\u0652]*\u0651').hasMatch(rawWord);
    if (hasGhunnah && hold < const Duration(milliseconds: 300)) {
      notes.add('الغنة قصيرة — غُنّ بمقدار حركتين.');
    }
    if (notes.isEmpty) return null;
    return notes.join(' — ');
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
      // مسافة ليفنشتاين للاستبدال فقط: تشخيص يُسجَّل مع الخطأ.
      editDistance: type == RecitationErrorType.substituted &&
              spokenWord != null
          ? levenshteinDistance(spokenWord, token.normalizedWord)
          : null,
    );
  }

  /// ملاحظات تجويد آلية مبسطة لكلمة واحدة، أو null.
  ///
  /// استدلال حرفي محلي فقط من النص نفسه (دون أي بيانات خارجية):
  /// الإقلاب، الإدغام، الإخفاء، الغنة المشددة، القلقلة، المد.
  /// كلها تقديرية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن.
  ///
  /// [nextWord] كلمة الآية التالية (بالنص الأصلي مع التشكيل) لالتقاط
  /// أحكام النون الساكنة والتنوين عبر حدود الكلمات.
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

    // الإقلاب: نون ساكنة أو تنوين قبل باء.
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

    // الإخفاء الحقيقي: نون ساكنة أو تنوين قبل حرف من حروف الإخفاء.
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
