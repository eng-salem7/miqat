import '../../../core/storage/hive_boxes.dart';
import '../domain/quran_models.dart';

/// Local storage for the last-read page and verse bookmarks, backed by Hive.
///
/// Keys in the bookmarks box:
/// - "last_read_page" -> int
/// - `ayah:<globalAyahNumber>` -> { surah, inSurah, page, createdAt (ms) }
class QuranBookmarkStore {
  static const String _lastReadPageKey = 'last_read_page';
  static const String _bookmarkPrefix = 'ayah:';

  int? lastReadPage() {
    final value = HiveBoxes.bookmarksBox.get(_lastReadPageKey);
    return value is int ? value : null;
  }

  Future<void> saveLastReadPage(int page) =>
      HiveBoxes.bookmarksBox.put(_lastReadPageKey, page);

  List<Bookmark> listAll() {
    final box = HiveBoxes.bookmarksBox;
    final result = <Bookmark>[];

    for (final key in box.keys) {
      if (key is! String || !key.startsWith(_bookmarkPrefix)) continue;
      final raw = box.get(key);
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);

      result.add(Bookmark(
        ayahNumber: int.parse(key.substring(_bookmarkPrefix.length)),
        numberInSurah: map['inSurah'] as int,
        surahNumber: map['surah'] as int,
        page: map['page'] as int,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      ));
    }

    result.sort((a, b) => a.ayahNumber.compareTo(b.ayahNumber));
    return result;
  }

  Future<void> add(Ayah ayah) => HiveBoxes.bookmarksBox.put(
        '$_bookmarkPrefix${ayah.number}',
        {
          'surah': ayah.surahNumber,
          'inSurah': ayah.numberInSurah,
          'page': ayah.page,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        },
      );

  Future<void> remove(int ayahNumber) =>
      HiveBoxes.bookmarksBox.delete('$_bookmarkPrefix$ayahNumber');
}
