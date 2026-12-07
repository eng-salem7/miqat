import 'package:shared_preferences/shared_preferences.dart';

/// Set of Mushaf pages (1..604) the user has opened, stored locally in
/// SharedPreferences so reading progress works fully offline.
///
/// Stored as a string list of page numbers under a single key.
class ReadingProgressStore {
  static const String _key = 'miqat_read_pages_v1';

  static Future<Set<int>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key);
    if (raw == null) return <int>{};
    return raw.map(int.tryParse).whereType<int>().toSet();
  }

  static Future<void> save(Set<int> pages) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      pages.map((p) => p.toString()).toList(),
    );
  }
}
