import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// آخر موضع وصل إليه المستخدم في القصص والأذكار.
///
/// آخر صفحة قرآن محفوظة أصلاً في Hive عبر [lastReadPageProvider]، أما آخر
/// قصة وآخر ذكر فيُحفظان هنا في SharedPreferences (أوفلاين بالكامل).
class ResumeData {
  const ResumeData({
    this.storyKind,
    this.storyId,
    this.storyTitle,
    this.dhikrCategoryId,
    this.dhikrTitle,
  });

  /// نوع القصة: 'prophet' لقصص الأنبياء أو 'islamic' للقصص الإسلامية.
  final String? storyKind;
  final String? storyId;
  final String? storyTitle;
  final String? dhikrCategoryId;
  final String? dhikrTitle;

  bool get hasStory => storyId != null && storyId!.isNotEmpty;
  bool get hasDhikr => dhikrCategoryId != null && dhikrCategoryId!.isNotEmpty;
  bool get isEmpty => !hasStory && !hasDhikr;
}

class ResumeStore {
  static const String _storyKindKey = 'resume_last_story_kind';
  static const String _storyIdKey = 'resume_last_story_id';
  static const String _storyTitleKey = 'resume_last_story_title';
  static const String _dhikrCategoryIdKey = 'resume_last_dhikr_category_id';
  static const String _dhikrTitleKey = 'resume_last_dhikr_title';

  static Future<ResumeData> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ResumeData(
      storyKind: prefs.getString(_storyKindKey),
      storyId: prefs.getString(_storyIdKey),
      storyTitle: prefs.getString(_storyTitleKey),
      dhikrCategoryId: prefs.getString(_dhikrCategoryIdKey),
      dhikrTitle: prefs.getString(_dhikrTitleKey),
    );
  }

  static Future<void> saveLastStory({
    required String kind,
    required String id,
    required String title,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storyKindKey, kind);
    await prefs.setString(_storyIdKey, id);
    await prefs.setString(_storyTitleKey, title);
  }

  static Future<void> saveLastDhikr({
    required String categoryId,
    required String title,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dhikrCategoryIdKey, categoryId);
    await prefs.setString(_dhikrTitleKey, title);
  }
}

class ResumeNotifier extends StateNotifier<ResumeData> {
  ResumeNotifier() : super(const ResumeData()) {
    _load();
  }

  Future<void> _load() async {
    state = await ResumeStore.load();
  }

  Future<void> saveStory({
    required String kind,
    required String id,
    required String title,
  }) async {
    await ResumeStore.saveLastStory(kind: kind, id: id, title: title);
    state = await ResumeStore.load();
  }

  Future<void> saveDhikr({
    required String categoryId,
    required String title,
  }) async {
    await ResumeStore.saveLastDhikr(categoryId: categoryId, title: title);
    state = await ResumeStore.load();
  }
}

/// آخر قصة وآخر ذكر فتحهما المستخدم (للقرآن انظر lastReadPageProvider).
final resumeProvider =
    StateNotifierProvider<ResumeNotifier, ResumeData>(
  (ref) => ResumeNotifier(),
);
