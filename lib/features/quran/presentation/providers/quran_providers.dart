import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/quran_bookmark_store.dart';
import '../../data/quran_repository.dart';
import '../../data/reading_progress_store.dart';
import '../../domain/quran_models.dart';

final quranRepositoryProvider = Provider<QuranRepository>((ref) => QuranRepository());

final quranDataProvider = FutureProvider<QuranData>(
  (ref) => ref.watch(quranRepositoryProvider).load(),
);

final quranBookmarkStoreProvider = Provider<QuranBookmarkStore>((ref) => QuranBookmarkStore());

/// Last page the user viewed. Null if the user has never opened the reader.
final lastReadPageProvider = StateNotifierProvider<LastReadPageNotifier, int?>(
  (ref) => LastReadPageNotifier(ref.watch(quranBookmarkStoreProvider)),
);

final bookmarksProvider = StateNotifierProvider<BookmarksNotifier, List<Bookmark>>(
  (ref) => BookmarksNotifier(ref.watch(quranBookmarkStoreProvider)),
);

class LastReadPageNotifier extends StateNotifier<int?> {
  LastReadPageNotifier(this._store) : super(_store.lastReadPage());

  final QuranBookmarkStore _store;

  Future<void> save(int page) async {
    if (state == page) return;
    state = page;
    await _store.saveLastReadPage(page);
  }
}

/// Pages of the Mushaf the user has opened (for per-surah/juz progress).
/// Loaded from SharedPreferences; empty until the first page is read.
final readingProgressProvider =
    StateNotifierProvider<ReadingProgressNotifier, Set<int>>(
  (ref) => ReadingProgressNotifier(),
);

class ReadingProgressNotifier extends StateNotifier<Set<int>> {
  ReadingProgressNotifier() : super(const <int>{}) {
    _load();
  }

  Future<void> _load() async {
    state = await ReadingProgressStore.load();
  }

  Future<void> markRead(int page) async {
    if (state.contains(page)) return;
    state = {...state, page};
    await ReadingProgressStore.save(state);
  }
}

class BookmarksNotifier extends StateNotifier<List<Bookmark>> {
  BookmarksNotifier(this._store) : super(_store.listAll());

  final QuranBookmarkStore _store;

  bool isBookmarked(int ayahNumber) => state.any((b) => b.ayahNumber == ayahNumber);

  /// Adds the bookmark if missing, removes it otherwise. Returns true when it was added.
  Future<bool> toggle(Ayah ayah) async {
    if (isBookmarked(ayah.number)) {
      await _store.remove(ayah.number);
      state = state.where((b) => b.ayahNumber != ayah.number).toList();
      return false;
    }

    await _store.add(ayah);
    state = [
      ...state,
      Bookmark(
        ayahNumber: ayah.number,
        numberInSurah: ayah.numberInSurah,
        surahNumber: ayah.surahNumber,
        page: ayah.page,
        createdAt: DateTime.now(),
      ),
    ]..sort((a, b) => a.ayahNumber.compareTo(b.ayahNumber));
    return true;
  }
}
