/// Removes tashkeel and unifies common letter forms so searches match regardless of diacritics.
///
/// NOTE: Dagger Alif (ٰ U+0670) is intentionally NOT stripped: in Uthmani
/// text it stands for a pronounced Alif (e.g. ٱلْعَٰلَمِينَ), so it is
/// mapped to 'ا' below. The same applies to superscript Waw (ۦ -> و)
/// and superscript Yeh (ۥ -> ي). Stripping them would make words like
/// "العالمين" unfindable and unmatchable during recitation.
final RegExp _tashkeel = RegExp('[ؐ-ًؚ-ٟۖ-ۭ]');
final RegExp _alefVariants = RegExp('[إأآٱ]');

/// Words written in Uthmani spelling with a silent Waw carrying a dagger
/// Alif (وٰ), pronounced as a plain Alif — e.g. الصَّلَوٰةَ is pronounced
/// "الصلاة", الزَّكَوٰةَ is "الزكاة", الْحَيَوٰةَ is "الحياة".
/// Keys and values are in *normalized* form (tashkeel stripped, ة -> ه),
/// so the map is applied after normalization as a safety net for
/// spellings where the وٰ -> ا rule below does not fire (variant
/// orthographies, e.g. the copy in assets/data/tajweed.json).
/// The general وٰ -> ا rule handles the common case; this map covers
/// the attested forms found in assets/data/quran.json.
const Map<String, String> uthmaniWordForms = {
  'الصلوه': 'الصلاه',
  'الزكوه': 'الزكاه',
  'الحيوه': 'الحياه',
  'مشكوه': 'مشكاه',
  'منوه': 'مناه',
  'الربوه': 'الربا',
  'الربوا': 'الربا',
};

/// Applies [uthmaniWordForms] to every word of already-normalized text.
/// Substring matching keeps prefixed forms working (e.g. "والصلوه" ->
/// "والصلاه", "بالزكوه" -> "بالزكاه").
///
/// خاصية إضافية — «إله»: الرسم العثماني إِلَٰهَ يُطبَّع بعد قاعدة
/// الألف الخنجرية إلى «الاه»، بينما الإملاء المعتاد والمنطوق «اله»
/// (بلا ألف). تُحوَّل «الاه» إلى «اله» بشرط ألا يليها «ل»، حتى لا
/// تُمسّ كلمات مثل «الأهل» (الاهل) و«أهلنا» — فتلك ليست من عائلة
/// إله، بل الألف فيها أصلية. الشرط (?!ل) هو ما يفصل بينهما.
String standardizeUthmaniWords(String normalizedText) {
  return normalizedText.split(' ').map((word) {
    var result = word;
    for (final entry in uthmaniWordForms.entries) {
      if (result.contains(entry.key)) {
        result = result.replaceAll(entry.key, entry.value);
      }
    }
    result = result.replaceAll(RegExp(r'الاه(?!ل)'), 'اله');
    return result;
  }).join(' ');
}

String normalizeArabic(String input) {
  // Uthmani Waw carrying a dagger Alif (وٰ) FIRST: the Waw is silent
  // and the dagger Alif is the pronounced vowel, so the pair collapses
  // to a single Alif — الصَّلَوٰةَ -> الصلاة, الزَّكَوٰةَ -> الزكاة,
  // الْحَيَوٰةَ -> الحياة. The وٰا form (الرِّبَوٰا -> الربا) collapses
  // first so it does not leave a doubled Alif; وٰٓا (الرِّبَوٰٓا۟)
  // likewise, with a maddah between the dagger Alif and the Alif.
  // This must run before the generic dagger-Alif mapping below, which
  // would turn وٰ into وا.
  // Alif Maqsura carrying a dagger Alif (ىٰ) next, and it depends on
  // position: mid-word it becomes a full Alif — أَدْرَىٰكَ -> ادراك،
  // ٱلتَّوْرَىٰةِ -> التوراه، هَدَىٰنَا -> هدانا — because standard
  // spelling writes a plain Alif before a suffix; word-finally it is
  // just the maqsura itself — عَلَىٰ -> علي، مُوسَىٰ -> موسي،
  // حَتَّىٰ -> حتي — because standard spelling keeps the maqsura ى.
  // The generic ٰ -> ا below would wrongly give "عليا" and "موسيا".
  // Superscript letters next: the tashkeel range below (ۖ-ۭ) would
  // otherwise delete superscript Waw/Yeh before they can be mapped.
  // Also strips the BOM found at the start of the first ayah's text.
  // NOTE: السَّمَٰوَٰتِ is NOT affected by the وٰ rule: its Waw
  // carries a Fatha between Waw and dagger Alif (وَٰ), so the generic
  // mapping gives السماوات correctly.
  final normalized = input
      .replaceAll('\uFEFF', '')
      .replaceAll('وٰٓا', 'ا')
      .replaceAll('وٰا', 'ا')
      .replaceAll('وٰ', 'ا')
      .replaceAllMapped(RegExp(r'ىٰ(?=[\u0621-\u064A])'), (_) => 'ا')
      .replaceAll('ىٰ', 'ى')
      .replaceAll('ٰ', 'ا')
      .replaceAll('ۦ', 'و')
      .replaceAll('ۥ', 'ي')
      .replaceAll(_tashkeel, '')
      .replaceAll(_alefVariants, 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .trim();
  return standardizeUthmaniWords(normalized);
}

const List<String> _arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

String toArabicDigits(int number) =>
    number.toString().split('').map((c) => _arabicDigits[int.parse(c)]).join();

/// علامة نهاية الآية في المصحف: ۝ يليها رقم الآية بالأرقام المشرقية
/// (مثال: ۝١). تُستخدم موحّدة في كل مواضع عرض الآيات بدل ﴿١﴾.
String ayahEndMarker(int ayahNumberInSurah) =>
    '۝${toArabicDigits(ayahNumberInSurah)}';

/// يحوّل الأرقام الغربية (0-9) داخل نص إلى أرقام عربية مشرقية،
/// ويترك بقية النص كما هو (للنسب والأحجام المنسّقة بـ toStringAsFixed).
String convertWesternDigits(String text) => text.split('').map((c) {
      final d = int.tryParse(c);
      return d == null ? c : _arabicDigits[d];
    }).join();
