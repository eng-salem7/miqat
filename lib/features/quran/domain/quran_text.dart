/// Removes tashkeel and unifies common letter forms so searches match regardless of diacritics.
final RegExp _tashkeel = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭ]');
final RegExp _alefVariants = RegExp('[إأآٱ]');

String normalizeArabic(String input) {
  return input
      .replaceAll(_tashkeel, '')
      .replaceAll(_alefVariants, 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .trim();
}

const List<String> _arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

String toArabicDigits(int number) =>
    number.toString().split('').map((c) => _arabicDigits[int.parse(c)]).join();
