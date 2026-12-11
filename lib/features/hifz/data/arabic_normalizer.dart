import '../../quran/domain/quran_text.dart'
    show standardizeUthmaniWords;

/// Comprehensive Arabic Normalizer utility for voice search matching,
/// speech recognition processing, and Quranic text comparisons.
class ArabicNormalizer {
  ArabicNormalizer._();

  // Arabic Tashkeel (diacritics: Fatha, Damma, Kasra, Sukun, Tanween, Shadda).
  // NOTE: Dagger Alif (U+0670 ٰ) is NOT stripped — in Uthmani text it stands
  // for a pronounced Alif (e.g. ٱلْعَٰلَمِينَ), so normalize() maps it to 'ا'
  // below instead of deleting it. The same applies to superscript Waw/Yeh.
  static final RegExp _tashkeelRegex = RegExp(r'[\u064B-\u065F]');

  // Tatweel / Kashida (ـ)
  static final RegExp _tatweelRegex = RegExp(r'[\u0640]');

  // Quranic recitation pause marks, signs and punctuation
  static final RegExp _quranicMarksRegex = RegExp(r'[\u06D6-\u06ED\u0615-\u061A\uFD3E\uFD3Fۖۗۚۛۜ۞۩]');

  // Common Arabic and standard punctuation
  static final RegExp _punctuationRegex = RegExp(r'[،؛؟\.\!\?\:\;\-\–\—"“”‘’«»\(\)\[\]\{\}\<\>\/]');

  // Multiple spaces
  static final RegExp _extraSpacesRegex = RegExp(r'\s+');

  /// Normalizes Arabic text for flexible phonetic and fuzzy matching:
  /// 1. Strips Tashkeel, Tatweel, and Quranic recitation marks.
  /// 2. Unifies all forms of Alif (أ, إ, آ, ٱ) into a plain Alif (ا).
  /// 3. Normalizes Taa Marbuta (ة) to Haa (ه).
  /// 4. Normalizes Alif Maqsura (ى) to Yaa (ي).
  /// 5. Removes punctuation and trims whitespace.
  static String normalize(String input) {
    if (input.isEmpty) return '';

    String text = input;

    // Byte-order mark: assets/data/quran.json carries one at the start of
    // the very first ayah's text; it is not part of the words.
    text = text.replaceAll('\uFEFF', '');

    // 0. Uthmani Waw carrying a dagger Alif (وٰ) FIRST: the Waw is
    // silent and the dagger Alif is the pronounced vowel, so the pair
    // collapses to one Alif — الصَّلَوٰةَ -> الصلاة, الزَّكَوٰةَ ->
    // الزكاة, الْحَيَوٰةَ -> الحياة, الرِّبَوٰا -> الربا (وٰا first, so
    // it does not leave a doubled Alif; وٰٓا likewise for الرِّبَوٰٓا۟).
    // Must run before the generic dagger-Alif mapping below, which
    // would turn وٰ into وا.
    // 0a. Alif Maqsura carrying a dagger Alif (ىٰ): mid-word it
    // becomes a full Alif (أَدْرَىٰكَ -> ادراك، هَدَىٰنَا -> هدانا)؛
    // word-finally it is just the maqsura (عَلَىٰ -> علي، مُوسَىٰ ->
    // موسي، حَتَّىٰ -> حتي). The generic ٰ -> ا below would wrongly
    // give "عليا" and "موسيا".
    // 0b. Uthmani superscript letters (before any stripping, because
    // the Quranic-marks range below would otherwise delete them):
    // Dagger Alif (ٰ) -> Alif, superscript Waw (ۦ) -> Waw, superscript
    // Yeh (ۥ) -> Yeh. They are pronounced letters, not diacritics:
    // e.g. ٱلْعَٰلَمِينَ must become "العالمين", not "العلمين".
    // NOTE: السَّمَٰوَٰتِ is NOT affected by the وٰ rule: its Waw
    // carries a Fatha between Waw and dagger Alif (وَٰ).
    text = text
        .replaceAll('وٰٓا', 'ا')
        .replaceAll('وٰا', 'ا')
        .replaceAll('وٰ', 'ا')
        .replaceAllMapped(RegExp(r'ىٰ(?=[\u0621-\u064A])'), (_) => 'ا')
        .replaceAll('ىٰ', 'ى')
        .replaceAll('ٰ', 'ا')
        .replaceAll('ۦ', 'و')
        .replaceAll('ۥ', 'ي');

    // 1. Remove Tashkeel and Quranic stop marks
    text = text.replaceAll(_tashkeelRegex, '');
    text = text.replaceAll(_tatweelRegex, '');
    text = text.replaceAll(_quranicMarksRegex, '');
    text = text.replaceAll(_punctuationRegex, ' ');

    // 2. Normalize Alif variations
    text = text
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا');

    // 2ب. توحيد صور الهمزة الأخرى: واو الهمزة (ؤ) إلى واو،
    // وياء الهمزة (ئ) إلى ياء — كما يخرجها التعرف الصوتي
    // أحياناً بصور مختلفة عن الرسم العثماني.
    text = text.replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');

    // 3. Normalize Taa Marbuta
    text = text.replaceAll('ة', 'ه');

    // 4. Normalize Alif Maqsura
    text = text.replaceAll('ى', 'ي');

    // 5. Clean up whitespace
    text = text.replaceAll(_extraSpacesRegex, ' ').trim();

    // 6. Safety net for Uthmani spellings: explicit word map
    // (see uthmaniWordForms in quran_text.dart) for forms where the
    // وٰ -> ا rule above did not fire.
    return standardizeUthmaniWords(text);
  }

  /// الاسم الذي وصفه تصميم التسميع الأوفلاين (بأسلوب مسبار القرآن):
  /// `normalizeArabicText` — تطبيع نص عربي للمقارنة مع الكلمة
  /// المستهدفة: يحذف التشكيل ويوحّد الحروف (أ/إ/آ/ٱ -> ا،
  /// ى -> ي، ة -> ه، ؤ -> و، ئ -> ي) ثم يقارن النتيجة.
  /// نقطة الدخول المسماة للتصميم؛ تنفذ عبر [normalize].
  static String normalizeArabicText(String input) => normalize(input);

  /// Strips only Tashkeel while preserving original Arabic letter shapes.
  static String stripTashkeel(String input) {
    return input
        .replaceAll(_tashkeelRegex, '')
        .replaceAll(_tatweelRegex, '')
        .replaceAll(_quranicMarksRegex, '');
  }

  /// Checks if a voice query matches an Ayah text using normalized Arabic comparison.
  static bool matches(String query, String targetAyahText) {
    final normQuery = normalize(query);
    if (normQuery.isEmpty) return false;

    final normTarget = normalize(targetAyahText);
    return normTarget.contains(normQuery);
  }
}
