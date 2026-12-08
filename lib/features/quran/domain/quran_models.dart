/// One verse. Field names match risan/quran-json.
class Ayah {
  const Ayah({
    required this.number,
    required this.numberInSurah,
    required this.surahNumber,
    required this.text,
    required this.normalizedText,
    required this.juz,
    required this.page,
  });

  /// Global verse number, 1 to 6236.
  final int number;

  /// Verse number within its surah.
  final int numberInSurah;
  final int surahNumber;

  /// Uthmani text with tashkeel.
  final String text;

  /// Text without tashkeel and with unified letter forms, used for search.
  final String normalizedText;

  /// Juz number, 1 to 30.
  final int juz;

  /// Mushaf page number, 1 to 604.
  final int page;
}

class Surah {
  const Surah({
    required this.number,
    required this.name,
    required this.englishName,
    required this.englishNameTranslation,
    required this.revelationType,
    required this.ayahs,
    this.basmala,
  });

  final int number;
  final String name;
  final String englishName;
  final String englishNameTranslation;
  final String revelationType;
  final List<Ayah> ayahs;

  /// نص البسملة كما وردت في البيانات، لتُعرض كترويسة غير مرقّمة
  /// في بداية السورة.
  ///
  /// البسملة ليست آية — عدا الفاتحة حيث هي الآية رقم 1 — ففي
  /// السور 2–114 (عدا التوبة) تُفصل عن نص الآية 1 عند القراءة
  /// وتُحفظ هنا. null في الفاتحة (البسملة فيها آية مرقّمة) وفي
  /// التوبة (لا بسملة لها أصلاً).
  final String? basmala;
}

/// Parsed Quran with indexes by page and juz, built once at load time.
class QuranData {
  const QuranData({
    required this.surahs,
    required this.pages,
    required this.juzs,
  });

  final List<Surah> surahs;

  /// Page number (1..604) to the verses on that page, in order.
  final Map<int, List<Ayah>> pages;

  /// Juz number (1..30) to the verses in that juz, in order.
  final Map<int, List<Ayah>> juzs;

  Surah surah(int number) => surahs.firstWhere((s) => s.number == number);
}

class QuranSearchHit {
  const QuranSearchHit({required this.surah, required this.ayah});

  final Surah surah;
  final Ayah ayah;
}

class Bookmark {
  const Bookmark({
    required this.ayahNumber,
    required this.numberInSurah,
    required this.surahNumber,
    required this.page,
    required this.createdAt,
  });

  /// Global verse number. This is the stable key.
  final int ayahNumber;
  final int numberInSurah;
  final int surahNumber;
  final int page;
  final DateTime createdAt;
}
