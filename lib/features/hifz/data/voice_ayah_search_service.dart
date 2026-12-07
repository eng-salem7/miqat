import 'arabic_normalizer.dart';
import '../../quran/domain/quran_models.dart';
import '../../quran/domain/quran_text.dart';

/// نتيجة بحث صوتي واحدة عن آية، مع درجة مطابقة.
class VoiceAyahSearchHit {
  const VoiceAyahSearchHit({
    required this.surah,
    required this.ayah,
    required this.score,
    required this.coverage,
  });

  final Surah surah;
  final Ayah ayah;

  /// درجة المطابقة (0-100 تقريباً): العبارة الكاملة أعلى من الكلمات الجزئية.
  final double score;

  /// نسبة كلمات الاستعلام الموجودة في الآية (0.0 - 1.0).
  final double coverage;

  int get juz => ayah.juz;
  int get page => ayah.page;

  /// موضع الآية في المصحف كما يُعرض للمستخدم.
  String get mushafPosition =>
      '${surah.name} · الآية ${toArabicDigits(ayah.numberInSurah)} · الجزء ${toArabicDigits(juz)} · صفحة ${toArabicDigits(page)}';
}

/// بحث صوتي عن الآيات — خالص (Pure Dart) بلا اعتماد على Flutter.
///
/// يطابق كلام المستخدم المنطوق (أو المكتوب) مع نص القرآن المحلي بعد
/// تطبيعه، ويرتّب النتائج: العبارة الكاملة أولاً، ثم أعلى تغطية
/// للكلمات، ثم الترتيب الأقرب في النص. لا يحتاج إنترنت.
///
/// قيود: المطابقة نصية بعد تطبيع التشكيل؛ فإن سمع جهاز التعرف كلمة
/// مختلفة تماماً عن المقصود، فلن تظهر الآية. جرّب نطق مقطع أطول أو
/// الكتابة اليدوية كبديل.
class VoiceAyahSearchService {
  VoiceAyahSearchService._();

  /// يبحث في كل آيات [data] عن [query] ويعيد أفضل [limit] نتيجة مرتبة.
  static List<VoiceAyahSearchHit> search(
    QuranData data,
    String query, {
    int limit = 20,
  }) {
    final normalizedQuery = ArabicNormalizer.normalize(query);
    if (normalizedQuery.length < 2) return const [];

    final queryWords = normalizedQuery
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (queryWords.isEmpty) return const [];

    final hits = <VoiceAyahSearchHit>[];
    for (final surah in data.surahs) {
      for (final ayah in surah.ayahs) {
        final normalizedAyah = ArabicNormalizer.normalize(ayah.text);
        final hit = _scoreAyah(surah, ayah, normalizedAyah, queryWords);
        if (hit != null) hits.add(hit);
      }
    }

    hits.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final bySurah = a.surah.number.compareTo(b.surah.number);
      if (bySurah != 0) return bySurah;
      return a.ayah.numberInSurah.compareTo(b.ayah.numberInSurah);
    });

    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  static VoiceAyahSearchHit? _scoreAyah(
    Surah surah,
    Ayah ayah,
    String normalizedAyah,
    List<String> queryWords,
  ) {
    final normalizedQuery = queryWords.join(' ');

    // 1. العبارة الكاملة كما هي: أقوى إشارة.
    if (normalizedAyah.contains(normalizedQuery)) {
      return VoiceAyahSearchHit(
        surah: surah,
        ayah: ayah,
        score: 100,
        coverage: 1,
      );
    }

    // 1b. العبارة الكاملة دون الألفات: الرسم العثماني والإملاء اليومي
    // يختلفان في بعض المدود (انظر RecitationEngine.wordsMatch)،
    // فتُقبل المطابقة بدرجة أقل قليلاً من التطابق التام.
    final looseQuery = normalizedQuery.replaceAll('ا', '');
    final looseAyah = normalizedAyah.replaceAll('ا', '');
    if (looseQuery.length >= 4 && looseAyah.contains(looseQuery)) {
      return VoiceAyahSearchHit(
        surah: surah,
        ayah: ayah,
        score: 95,
        coverage: 1,
      );
    }

    // 2. تغطية الكلمات: كم كلمة من الاستعلام وردت في الآية؟
    final ayahWordList = normalizedAyah.split(RegExp(r'\s+'));
    var matched = 0;
    var firstPosition = -1;
    var lastPosition = -1;
    for (final word in queryWords) {
      var found = false;
      final looseWord = word.replaceAll('ا', '');
      for (var i = 0; i < ayahWordList.length; i++) {
        if (ayahWordList[i] == word ||
            (word.length >= 3 && ayahWordList[i].contains(word)) ||
            (looseWord.length >= 2 &&
                ayahWordList[i].replaceAll('ا', '') == looseWord)) {
          found = true;
          if (firstPosition == -1 || i < firstPosition) firstPosition = i;
          if (i > lastPosition) lastPosition = i;
          break;
        }
      }
      if (found) matched++;
    }

    if (matched == 0) return null;
    final coverage = matched / queryWords.length;

    // عبارات متعددة الكلمات: يشترط تغطية نصفها على الأقل.
    if (queryWords.length > 1 && coverage < 0.5) return null;

    // 3. مكافأة الترتيب: كلمات الاستعلام متقاربة وبالترتيب نفسه.
    var orderBonus = 0.0;
    if (matched > 1 && firstPosition >= 0 && lastPosition >= firstPosition) {
      final span = lastPosition - firstPosition + 1;
      if (span == matched) {
        orderBonus = 15;
      } else if (span <= matched + 1) {
        orderBonus = 8;
      }
    }

    // 4. مكافأة البداية: الآية تبدأ بكلمات الاستعلام.
    final startsBonus =
        normalizedAyah.startsWith(queryWords.first) ? 10.0 : 0.0;

    final score = coverage * 70 + orderBonus + startsBonus;
    return VoiceAyahSearchHit(
      surah: surah,
      ayah: ayah,
      score: score,
      coverage: coverage,
    );
  }
}
