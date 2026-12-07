import '../../hifz/data/arabic_normalizer.dart';
import '../../hifz/data/voice_ayah_search_service.dart';
import '../../quran/domain/quran_models.dart';
import '../../adhkar/data/comprehensive_adhkar_data.dart';
import '../../adhkar/domain/adhkar_models.dart';
import '../../islamic_library/data/hadith_service.dart';
import '../../islamic_library/data/islamic_content_service.dart';
import '../../islamic_library/data/names_of_allah_service.dart';
import '../../islamic_library/data/prophet_stories_service.dart';
import '../../islamic_library/domain/hadith_models.dart';
import '../../islamic_library/domain/islamic_content.dart';
import '../../islamic_library/domain/names_of_allah_model.dart';
import '../../islamic_library/domain/prophet_story_models.dart';

/// نتيجة ذكر واحد في البحث الموحّد.
class DhikrSearchHit {
  const DhikrSearchHit({required this.category, required this.dhikr});

  final AdhkarCategoryItem category;
  final DetailedDhikr dhikr;
}

/// أنواع نتائج المكتبة في البحث الموحّد.
enum LibraryHitKind { prophet, hadith, name, story }

/// نتيجة واحدة من المكتبة: قصة نبي، أو حديث، أو اسم من أسماء الله،
/// أو قصة إسلامية. الحقول غير المستخدمة لنوعٍ ما تبقى null.
class LibrarySearchHit {
  const LibrarySearchHit({
    required this.kind,
    required this.title,
    required this.subtitle,
    this.prophet,
    this.collectionInfo,
    this.hadith,
    this.name,
    this.story,
  });

  final LibraryHitKind kind;
  final String title;
  final String subtitle;
  final ProphetItem? prophet;
  final HadithCollectionInfo? collectionInfo;
  final HadithItem? hadith;
  final NameOfAllah? name;
  final IslamicContent? story;
}

/// كل نتائج البحث الموحّد، مقسّمة حسب المصدر.
class UnifiedSearchResults {
  const UnifiedSearchResults({
    this.ayahs = const [],
    this.adhkar = const [],
    this.library = const [],
  });

  final List<VoiceAyahSearchHit> ayahs;
  final List<DhikrSearchHit> adhkar;
  final List<LibrarySearchHit> library;

  bool get isEmpty => ayahs.isEmpty && adhkar.isEmpty && library.isEmpty;
  int get totalCount => ayahs.length + adhkar.length + library.length;
}

/// البحث الموحّد (البند 8): كلمة واحدة تبحث في القرآن والأذكار
/// والمكتبة معاً، من النصوص المحلية أوفلاين، دون بناء فهارس جديدة:
/// - الآيات: خدمة البحث الصوتي/النصي الموجودة
///   ([VoiceAyahSearchService]) على نص القرآن المحلي.
/// - الأذكار: مطابقة بعد تطبيع العربية على بيانات الأذكار المحلية.
/// - المكتبة: خدماتها الموجودة (قصص الأنبياء، أسماء الله الحسنى،
///   القصص الإسلامية عبر [IslamicContentService]، والأحاديث عبر
///   [HadithService]).
///
/// قيد معروف: البحث النصي الكامل في الأحاديث يقتصر على كتب
/// الأربعينات الثلاثة (النووية والقدسية وشاه ولي الله، ~١٢٢ حديثاً)
/// لأن الصحيحين والموطأ معاً أكثر من ١٢ ألف حديث، وتحميلها كلها
/// وفحصها عند كل حرف يكتبه المستخدم ثقيل على الجهاز؛ أما كتب
/// الصحاح فيُبحث فيها بعنوان الكتاب ومؤلفه، والبحث النصي الكامل
/// فيها موجود أصلاً داخل قارئ الحديث نفسه.
class UnifiedSearchService {
  UnifiedSearchService._();

  static const int ayahLimit = 8;
  static const int dhikrLimit = 8;
  static const int libraryLimit = 10;

  /// بحث خالص (بلا تحميل أصول): الآيات والأذكار فقط.
  /// قابل للاختبار دون Flutter، ويُستخدم أيضاً داخل [searchAll].
  static UnifiedSearchResults searchLocal(
    QuranData data,
    String query, {
    int ayahLimit = ayahLimit,
    int dhikrLimit = dhikrLimit,
  }) {
    final normalized = ArabicNormalizer.normalize(query);
    if (normalized.length < 2) return const UnifiedSearchResults();
    return UnifiedSearchResults(
      ayahs: VoiceAyahSearchService.search(
        data,
        query,
        limit: ayahLimit,
      ),
      adhkar: _searchAdhkar(normalized, limit: dhikrLimit),
    );
  }

  /// البحث الكامل: الآيات والأذكار (محلي خالص) + المكتبة (تحميل أصول).
  /// كل مصدر من المكتبة محمي بـ try/catch فلا يُسقط فشل مصدرٍ باقي النتائج.
  static Future<UnifiedSearchResults> searchAll(
    QuranData data,
    String query,
  ) async {
    final local = searchLocal(data, query);
    if (ArabicNormalizer.normalize(query).length < 2) return local;
    final library = await searchLibrary(query);
    return UnifiedSearchResults(
      ayahs: local.ayahs,
      adhkar: local.adhkar,
      library: library,
    );
  }

  /// بحث الأذكار بعد تطبيع العربية (تشكيل وهمزات وتاء مربوطة).
  static List<DhikrSearchHit> _searchAdhkar(
    String normalizedQuery, {
    int limit = dhikrLimit,
  }) {
    final queryWords = normalizedQuery
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 2)
        .toList();
    if (queryWords.isEmpty) return const [];

    bool matches(String text) {
      final normalized = ArabicNormalizer.normalize(text);
      if (normalized.contains(normalizedQuery)) return true;
      if (queryWords.length > 1) {
        final found = queryWords
            .where((w) => normalized.contains(w))
            .length;
        return found * 2 >= queryWords.length;
      }
      return false;
    }

    final hits = <DhikrSearchHit>[];
    final categories = {
      for (final c in adhkarCategories) c.id: c,
    };
    for (final dhikr in allDetailedAdhkar) {
      final category = categories[dhikr.categoryId];
      if (category == null) continue;
      if (matches(dhikr.text) ||
          matches(dhikr.virtue) ||
          matches(category.title)) {
        hits.add(DhikrSearchHit(category: category, dhikr: dhikr));
        if (hits.length >= limit) break;
      }
    }
    return hits;
  }

  /// بحث المكتبة عبر خدماتها الموجودة (أصول محلية أوفلاين).
  static Future<List<LibrarySearchHit>> searchLibrary(String query) async {
    final normalized = ArabicNormalizer.normalize(query);
    if (normalized.length < 2) return const [];
    final hits = <LibrarySearchHit>[];

    bool contains(String text) =>
        ArabicNormalizer.normalize(text).contains(normalized);

    final results = await Future.wait([
      _searchProphets(contains),
      _searchNames(contains),
      _searchStories(contains),
      _searchHadith(contains),
    ]);
    for (final list in results) {
      hits.addAll(list);
      if (hits.length >= libraryLimit) break;
    }
    return hits.length > libraryLimit
        ? hits.sublist(0, libraryLimit)
        : hits;
  }

  static Future<List<LibrarySearchHit>> _searchProphets(
    bool Function(String) contains,
  ) async {
    try {
      final prophets = await ProphetStoriesService.instance.getProphetsList();
      return prophets
          .where((p) => contains(p.nameAr) || contains(p.summaryAr))
          .map(
            (p) => LibrarySearchHit(
              kind: LibraryHitKind.prophet,
              title: p.nameAr,
              subtitle: 'قصة نبي · ${p.summaryAr}',
              prophet: p,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<LibrarySearchHit>> _searchNames(
    bool Function(String) contains,
  ) async {
    try {
      final names = await NamesOfAllahService.instance.getNames();
      return names
          .where((n) => contains(n.name) || contains(n.meaningAr))
          .map(
            (n) => LibrarySearchHit(
              kind: LibraryHitKind.name,
              title: n.name,
              subtitle: 'من أسماء الله الحسنى · ${n.meaningAr}',
              name: n,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<LibrarySearchHit>> _searchStories(
    bool Function(String) contains,
  ) async {
    try {
      final stories = await IslamicContentService().fetchContent(
        category: IslamicContentCategory.islamicStory,
      );
      return stories
          .where((s) => contains(s.title) || contains(s.contentBody))
          .map(
            (s) => LibrarySearchHit(
              kind: LibraryHitKind.story,
              title: s.title,
              subtitle: 'قصة إسلامية${s.author == null ? '' : ' · ${s.author}'}',
              story: s,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<LibrarySearchHit>> _searchHadith(
    bool Function(String) contains,
  ) async {
    final hits = <LibrarySearchHit>[];
    try {
      // عناوين كل المجموعات (بما فيها الصحاح) قابلة للبحث.
      for (final info in HadithService.availableCollections) {
        if (contains(info.title) ||
            contains(info.author) ||
            contains(info.description)) {
          hits.add(
            LibrarySearchHit(
              kind: LibraryHitKind.hadith,
              title: info.title,
              subtitle: 'حديث · ${info.author}',
              collectionInfo: info,
            ),
          );
        }
      }
      // النص الكامل للأحاديث في كتب الأربعينات فقط (انظر قيد الخدمة أعلاه).
      const fortiesKeys = {'nawawi40', 'qudsi40', 'shahwaliullah40'};
      for (final info in HadithService.availableCollections
          .where((c) => fortiesKeys.contains(c.key))) {
        try {
          final collection =
              await HadithService.instance.loadCollection(info);
          for (final hadith in collection.hadiths) {
            if (contains(hadith.arabic)) {
              hits.add(
                LibrarySearchHit(
                  kind: LibraryHitKind.hadith,
                  title: hadith.arabic,
                  subtitle: '${info.title} · حديث رقم ${hadith.idInBook}',
                  collectionInfo: info,
                  hadith: hadith,
                ),
              );
              if (hits.length >= libraryLimit) return hits;
            }
          }
        } catch (_) {
          continue;
        }
      }
    } catch (_) {
      return hits;
    }
    return hits;
  }
}
