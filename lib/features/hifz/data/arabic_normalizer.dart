/// Comprehensive Arabic Normalizer utility for voice search matching,
/// speech recognition processing, and Quranic text comparisons.
class ArabicNormalizer {
  ArabicNormalizer._();

  // Arabic Tashkeel (diacritics: Fatha, Damma, Kasra, Sukun, Tanween, Shadda, Dagger Alif)
  static final RegExp _tashkeelRegex = RegExp(r'[\u064B-\u065F\u0670]');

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

    // 3. Normalize Taa Marbuta
    text = text.replaceAll('ة', 'ه');

    // 4. Normalize Alif Maqsura
    text = text.replaceAll('ى', 'ي');

    // 5. Clean up whitespace
    text = text.replaceAll(_extraSpacesRegex, ' ').trim();

    return text;
  }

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
