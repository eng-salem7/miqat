import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class HiveBoxes {
  HiveBoxes._();

  static const String settings = 'settings';
  static const String bookmarks = 'bookmarks';
  static const String content = 'content';
  static const String tafsir = 'tafsir';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox<dynamic>(settings),
      Hive.openBox<dynamic>(bookmarks),
      Hive.openBox<dynamic>(content),
      Hive.openBox<dynamic>(tafsir),
    ]);
  }

  static Box<dynamic> get settingsBox => Hive.box<dynamic>(settings);
  static Box<dynamic> get bookmarksBox => Hive.box<dynamic>(bookmarks);
  static Box<dynamic> get contentBox => Hive.box<dynamic>(content);
  static Box<dynamic> get tafsirBox => Hive.box<dynamic>(tafsir);
}
