import '../domain/quran_models.dart';
import '../domain/quran_text.dart';

/// آية شبيهة بآية أخرى، مع درجة التشابه والكلمات المشتركة.
class SimilarAyah {
  const SimilarAyah({
    required this.ayah,
    required this.surah,
    required this.score,
    required this.sharedWords,
    required this.longestSharedPhrase,
  });

  /// الآية الشبيهة.
  final Ayah ayah;

  /// سورة الآية الشبيهة.
  final Surah surah;

  /// درجة التشابه (أعلى = أشد تشابهاً).
  final int score;

  /// الكلمات المطبَّعة المشتركة بين الآيتين (لتمييزها في العرض).
  final Set<String> sharedWords;

  /// أطول عبارة متتالية مشتركة بين الآيتين (كلمات مطبَّعة).
  final List<String> longestSharedPhrase;

  /// عدد الكلمات المشتركة.
  int get sharedWordCount => sharedWords.length;
}

/// خدمة «المتشابهات»: تجد الآيات التي تشترك مع آية معيّنة في عبارات
/// متطابقة أو متقاربة، من نص القرآن المحلي نفسه — دون إنترنت.
///
/// الفكرة: يُبنى فهرس عبارات (ثلاث كلمات متتالية) لكل الآيات مرة
/// واحدة عند أول استخدام ويُحفظ في الذاكرة؛ فالبحث عن شبيهات آية
/// ما يصير بحثاً في الفهرس بدل مسح القرآن كاملاً في كل مرة.
///
/// آية تُعدّ شبيهة إذا تشاركت مع الآية المطلوبة عبارة من ٣ كلمات
/// متتالية فأكثر، أو — للآيات القصيرة جداً التي لا تملك ٣ كلمات —
/// تشابهاً عالياً في كلماتها.
class MutashabihatService {
  MutashabihatService._(this._data);

  /// أقل عدد كلمات في العبارة المشتركة لتُعدّ الآية شبيهة.
  static const int minPhraseWords = 3;

  /// أقل طول عبارة مشتركة ليُعدّ التشابه «قوياً» (للنقطة الزرقاء
  /// في صفحة المصحف). قيس على البيانات الفعلية (6236 آية):
  /// عبارة من ٦ كلمات فأكثر تشمل 1131 آية (18.1%)، مقابل 68%
  /// لأي عبارة ثلاثية. عبارة من ٥ كلمات (28.3%) ما زالت تشمل
  /// عبارات صيغية شائعة جداً (مثل «ان الذين امنوا وعملوا
  /// الصالحات»)، و٧ كلمات (11.2%) تجعل النقاط نادرة. عدد
  /// العبارات الثلاثية المتميزة لا يضيف شيئاً هنا: كل آية بأطول
  /// عبارة ٥ كلمات فأكثر لديها ثلاثيتان متميزتان أصلاً.
  static const int strongMinPhraseWords = 6;

  /// أقصى عدد نتائج تُعرض لآية واحدة.
  static const int maxResults = 20;

  /// كلمات شائعة جداً لا تُحتسب وحدها تشابهاً (تظهر في مئات الآيات).
  static const Set<String> _stopWords = {
    'الله',
    'من',
    'في',
    'ما',
    'ان',
    'الي',
    'علي',
    'هو',
    'هي',
    'كان',
    'كانوا',
    'لهم',
    'لنا',
    'لكم',
    'انهم',
    'انها',
    'ذلك',
    'تلك',
    'هذا',
    'هذه',
    'او',
    'ثم',
    'قد',
    'لا',
    'لم',
    'لن',
    'اذا',
    'اذ',
    'يا',
    'رب',
    'انك',
    'انني',
  };

  static MutashabihatService? _instance;

  /// يعيد خدمة مبنية على [data]، ويعيد استخدام الفهرس المبني إن كان
  /// على نفس نسخة البيانات (البيانات تُحمَّل مرة واحدة وتُحفظ في الذاكرة).
  static MutashabihatService instanceFor(QuranData data) {
    final current = _instance;
    if (current != null && identical(current._data, data)) {
      return current;
    }
    final service = MutashabihatService._(data);
    service._buildIndex();
    _instance = service;
    return service;
  }

  final QuranData _data;

  /// العبارة الثلاثية (٣ كلمات متتالية مطبَّعة) -> أرقام الآيات العامة.
  final Map<String, List<int>> _trigramIndex = {};

  /// رقم الآية العام -> كلماتها المطبَّعة.
  final Map<int, List<String>> _ayahWords = {};

  /// رقم الآية العام -> الآية.
  final Map<int, Ayah> _ayahByNumber = {};

  void _buildIndex() {
    for (final surah in _data.surahs) {
      for (final ayah in surah.ayahs) {
        final words = _wordsOf(ayah);
        _ayahWords[ayah.number] = words;
        _ayahByNumber[ayah.number] = ayah;
        for (var i = 0; i + minPhraseWords <= words.length; i++) {
          final key = words.sublist(i, i + minPhraseWords).join(' ');
          (_trigramIndex[key] ??= <int>[]).add(ayah.number);
        }
      }
    }
  }

  /// كلمات الآية المطبَّعة (من النص المطبَّع المحفوظ مسبقاً في الآية).
  static List<String> _wordsOf(Ayah ayah) =>
      ayah.normalizedText.split(' ').where((w) => w.isNotEmpty).toList();

  /// عدد الآيات الشبيهة لآية ما (بدون ترتيب كامل — للعرض في القوائم).
  int similarCount(Ayah ayah) => _candidates(ayah).length;

  /// هل توجد آيات شبيهة لآية ما؟
  bool hasSimilar(Ayah ayah) => _candidates(ayah).isNotEmpty;

  /// هل توجد آية شبيهة بقوة؟ أي تشارك الآية عبارة متتالية من
  /// [strongMinPhraseWords] كلمات فأكثر مع آية أخرى. يفحص أطول
  /// عبارة مشتركة مع كل مرشح (لا أعلى درجة فقط، فقد يتصدر
  /// الترتيب مرشح بعبارة أقصر) ويتوقف عند أول تطابق قوي.
  /// الآيات الأقصر من الحد لا تُعدّ قوية أبداً، بما فيها الآيات
  /// القصيرة جداً التي يطابقها مسار الكلمة النادرة في [hasSimilar].
  bool hasStrongSimilar(Ayah ayah) {
    final targetWords = _ayahWords[ayah.number] ?? _wordsOf(ayah);
    if (targetWords.length < strongMinPhraseWords) return false;
    for (final number in _candidates(ayah)) {
      final words = _ayahWords[number]!;
      if (_longestCommonPhrase(targetWords, words).length >=
          strongMinPhraseWords) {
        return true;
      }
    }
    return false;
  }

  /// الآيات الشبيهة لآية ما، مرتبة بالأقوى أولاً.
  List<SimilarAyah> findSimilar(Ayah target, {int limit = maxResults}) {
    final targetWords = _ayahWords[target.number] ?? _wordsOf(target);
    if (targetWords.isEmpty) return const [];

    final candidates = _candidates(target);
    if (candidates.isEmpty) return const [];

    final scored = <_ScoredCandidate>[];
    for (final number in candidates) {
      final words = _ayahWords[number]!;
      final sharedWords = _sharedWords(targetWords, words);
      final longest = _longestCommonPhrase(targetWords, words);
      // الدرجة: العبارات المشتركة أثقل من الكلمات المنفردة.
      final trigramHits = _sharedTrigramCount(targetWords, words);
      final score =
          trigramHits * 10 + longest.length * 5 + sharedWords.length;
      scored.add(_ScoredCandidate(
        number: number,
        score: score,
        sharedWords: sharedWords,
        longestSharedPhrase: longest,
      ));
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.number.compareTo(b.number);
    });

    final result = <SimilarAyah>[];
    for (final entry in scored.take(limit)) {
      final ayah = _ayahByNumber[entry.number]!;
      result.add(SimilarAyah(
        ayah: ayah,
        surah: _data.surah(ayah.surahNumber),
        score: entry.score,
        sharedWords: entry.sharedWords,
        longestSharedPhrase: entry.longestSharedPhrase,
      ));
    }
    return result;
  }

  /// آيات السورة التي لها شبيهات، مع عدد شبيهات كل آية (للتصفح).
  List<({Ayah ayah, int count})> ayahsWithSimilar(Surah surah) {
    final result = <({Ayah ayah, int count})>[];
    for (final ayah in surah.ayahs) {
      final count = similarCount(ayah);
      if (count > 0) {
        result.add((ayah: ayah, count: count));
      }
    }
    return result;
  }

  /// المرشحون: أرقام الآيات التي تشارك الآية عبارة ثلاثية، أو — للآيات
  /// القصيرة — كلمة غير شائعة واحدة على الأقل.
  Set<int> _candidates(Ayah ayah) {
    final words = _ayahWords[ayah.number] ?? _wordsOf(ayah);
    final found = <int>{};
    for (var i = 0; i + minPhraseWords <= words.length; i++) {
      final key = words.sublist(i, i + minPhraseWords).join(' ');
      final hits = _trigramIndex[key];
      if (hits != null) found.addAll(hits);
    }
    if (found.isEmpty && words.length < minPhraseWords) {
      // آية قصيرة (مثل «مُدْهَامَّتَانِ»): أي آية تشاركها كلمة غير شائعة.
      for (final word in words) {
        if (_stopWords.contains(word)) continue;
        for (final entry in _ayahWords.entries) {
          if (entry.value.contains(word)) found.add(entry.key);
        }
      }
    }
    found.remove(ayah.number);
    return found;
  }

  /// الكلمات المشتركة بين قائمتي كلمات (بدون الكلمات الشائعة وحدها).
  static Set<String> _sharedWords(List<String> a, List<String> b) {
    final setB = b.toSet();
    final shared = <String>{};
    for (final word in a.toSet()) {
      if (setB.contains(word) && !_stopWords.contains(word)) {
        shared.add(word);
      }
    }
    return shared;
  }

  /// عدد العبارات الثلاثية المشتركة بين الآيتين.
  static int _sharedTrigramCount(List<String> a, List<String> b) {
    if (a.length < minPhraseWords || b.length < minPhraseWords) return 0;
    final trigramsB = <String>{};
    for (var i = 0; i + minPhraseWords <= b.length; i++) {
      trigramsB.add(b.sublist(i, i + minPhraseWords).join(' '));
    }
    var count = 0;
    for (var i = 0; i + minPhraseWords <= a.length; i++) {
      if (trigramsB.contains(a.sublist(i, i + minPhraseWords).join(' '))) {
        count++;
      }
    }
    return count;
  }

  /// أطول عبارة متتالية مشتركة بين قائمتي كلمات (برمجة ديناميكية بسيطة؛
  /// الآيات قصيرة فالكلفة مهملة).
  static List<String> _longestCommonPhrase(List<String> a, List<String> b) {
    var bestLength = 0;
    var bestEnd = 0; // نهاية العبارة في القائمة a
    final lengths = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      var prev = 0;
      for (var j = 1; j <= b.length; j++) {
        final temp = lengths[j];
        if (a[i - 1] == b[j - 1]) {
          lengths[j] = prev + 1;
          if (lengths[j] > bestLength) {
            bestLength = lengths[j];
            bestEnd = i;
          }
        } else {
          lengths[j] = 0;
        }
        prev = temp;
      }
    }
    if (bestLength == 0) return const [];
    return a.sublist(bestEnd - bestLength, bestEnd);
  }
}

class _ScoredCandidate {
  const _ScoredCandidate({
    required this.number,
    required this.score,
    required this.sharedWords,
    required this.longestSharedPhrase,
  });

  final int number;
  final int score;
  final Set<String> sharedWords;
  final List<String> longestSharedPhrase;
}

/// يميّز الكلمات المشتركة داخل نص آية عثماني: يعيد مقاطع نصية، كل
/// مقطع منها مميَّز إن كانت كلمته المطبَّعة ضمن [sharedWords].
List<({String text, bool highlighted})> highlightSharedWords(
  String uthmaniText,
  Set<String> sharedWords,
) {
  final result = <({String text, bool highlighted})>[];
  final words = uthmaniText.split(' ');
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    final normalized = normalizeArabic(word);
    result.add((
      text: i == words.length - 1 ? word : '$word ',
      highlighted: sharedWords.contains(normalized),
    ));
  }
  return result;
}
