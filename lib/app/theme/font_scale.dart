import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خيارات حجم الخط العام للتطبيق (البند 9).
///
/// عامل يُضرب في حجم الخط الأساسي في كل الشاشات عبر [TextScaler]
/// في [MiqatApp]، فيكبر أو يصغر معه نص الآيات والقصص والأذكار
/// وشاشات القراءة كلها دفعة واحدة، دون المساس بخط المصحف العثماني
/// ولا بالأرقام المشرقية (مُضاعِف النص لا يغيّر نوع الخط نفسه).
///
/// إعدادات A+/A- المحلية في شاشات القصص تبقى كما هي وتعمل فوق
/// هذا العامل العام، لأن حجمها المحلي نفسه يُضرب في المُضاعِف.
enum AppFontSize {
  small(0.9, 'صغير'),
  medium(1.0, 'متوسط'),
  large(1.15, 'كبير'),
  extraLarge(1.3, 'كبير جداً');

  const AppFontSize(this.factor, this.label);

  /// عامل الضرب في حجم الخط الأساسي.
  final double factor;

  /// التسمية العربية المعروضة في الإعدادات.
  final String label;

  static AppFontSize fromName(String? name) => AppFontSize.values
      .firstWhere((size) => size.name == name, orElse: () => AppFontSize.medium);
}

class FontScaleNotifier extends StateNotifier<AppFontSize> {
  FontScaleNotifier({AppFontSize initialSize = AppFontSize.medium})
      : super(initialSize) {
    _load();
  }

  static const String prefKey = 'app_font_size';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = AppFontSize.fromName(prefs.getString(prefKey));
    } catch (_) {}
  }

  Future<void> setSize(AppFontSize size) async {
    state = size;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKey, size.name);
    } catch (_) {}
  }
}

final fontScaleProvider =
    StateNotifierProvider<FontScaleNotifier, AppFontSize>(
  (ref) => FontScaleNotifier(),
);
