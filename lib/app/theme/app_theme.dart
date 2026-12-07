import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AndalusianPalette {
  AndalusianPalette._();

  // Dark Palette (الأخضر النبوي والذهبي الأصيل - مستوحى من القبة الخضراء والروضة الشريفة)
  static const Color darkBg = Color(0xFF061A12);
  static const Color darkSurface = Color(0xFF0D2B1E);
  static const Color darkModal = Color(0xFF133827);
  static const Color darkPrimary = Color(0xFF1B6B4A); // أخضر القبة النبوية
  static const Color darkAccentGold = Color(0xFFD4AF37); // الذهب النبوي الملكي الأصيل
  static const Color darkTextPrimary = Color(0xFFF0FDF4);
  static const Color darkTextSecondary = Color(0xFFA2BAAF);
  static const Color darkBorder = Color(0xFF1B4232);

  // Light Palette (ورق المصحف العتيق والأخضر النبوي)
  static const Color lightBg = Color(0xFFFDFBF7); // Warm Quran Parchment #FDFBF7
  static const Color lightSurface = Color(0xFFEFECE0);
  static const Color lightModal = Color(0xFFFFFFFF);
  static const Color lightPrimary = Color(0xFF1B6B4A); // Deep Prophetic Green
  static const Color lightAccentGold = Color(0xFFC59B27); // Antique Gold
  static const Color lightTextPrimary = Color(0xFF0D2B1E);
  static const Color lightTextSecondary = Color(0xFF3D594B);
  static const Color lightBorder = Color(0xFFD5CEBE);

  /// لون النص الأساسي حسب الوضع (فاتح/ليلي).
  static Color textPrimary(bool isDark) =>
      isDark ? darkTextPrimary : lightTextPrimary;

  /// لون النص الثانوي حسب الوضع (فاتح/ليلي).
  static Color textSecondary(bool isDark) =>
      isDark ? darkTextSecondary : lightTextSecondary;

  /// لون الحدود حسب الوضع (فاتح/ليلي).
  static Color border(bool isDark) => isDark ? darkBorder : lightBorder;

  /// الذهبي حسب الوضع (فاتح/ليلي).
  static Color gold(bool isDark) =>
      isDark ? darkAccentGold : lightAccentGold;

  /// الأخضر الأساسي (لون العناوين والأزرار الرئيسية).
  static const Color primaryGreen = Color(0xFF0B3D2E);

  /// لون البطاقات حسب الوضع (فاتح/ليلي).
  static Color card(bool isDark) => isDark ? darkSurface : lightModal;

  /// لون العناوين: الأخضر الداكن 0xFF0B3D2E في الفاتح،
  /// ويتحول إلى الذهبي في الليلي ليبقى مقروءاً على الخلفيات الداكنة.
  static Color heading(bool isDark) =>
      isDark ? darkAccentGold : const Color(0xFF0B3D2E);
}

/// رموز التصميم الموحّدة لكل الشاشات (البند 7):
/// نصف قطر واحد للبطاقات (16)، ونصف قطر أصغر للعناصر الداخلية (12)،
/// وحشوة موحّدة (16) ومسافات موحّدة، وظل خفيف واحد، ولوحة الألوان
/// نفسها من [AndalusianPalette] (الأخضر الداكن والذهبي).
/// أي بطاقة جديدة يجب أن تستخدم [AppDesign.cardDecoration] أو [MiqatCard]
/// بدل تعريف BoxDecoration خاص بها.
class AppDesign {
  AppDesign._();

  /// نصف قطر البطاقات الكبيرة.
  static const double cardRadius = 16;

  /// نصف قطر العناصر الداخلية (أيقونات، شارات، حقول).
  static const double innerRadius = 12;

  /// نصف قطر الشرائح الصغيرة (chips).
  static const double chipRadius = 8;

  /// حشوة الشاشة والبطاقة الموحّدة.
  static const double screenPadding = 16;
  static const double cardPadding = 16;

  /// المسافات العمودية/الأفقية الموحّدة بين العناصر.
  static const double sectionSpacing = 16;
  static const double itemSpacing = 12;

  static BorderRadius get cardBorderRadius =>
      BorderRadius.circular(cardRadius);
  static BorderRadius get innerBorderRadius =>
      BorderRadius.circular(innerRadius);

  /// ظل خفيف موحّد للبطاقات (بدل elevation متفاوت 0/2/4).
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];

  /// زخرفة البطاقة الموحّدة: لون البطاقة من السمة، حد ذهبي خفيف،
  /// نصف قطر 16، وظل خفيف.
  static BoxDecoration cardDecoration(bool isDark) => BoxDecoration(
        color: AndalusianPalette.card(isDark),
        borderRadius: cardBorderRadius,
        border: Border.all(color: AndalusianPalette.border(isDark)),
        boxShadow: cardShadow,
      );

  /// لون الذهبي حسب الوضع.
  static Color gold(bool isDark) => AndalusianPalette.gold(isDark);
}


class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    final scheme = const ColorScheme.dark(
      brightness: Brightness.dark,
      primary: AndalusianPalette.darkPrimary,
      onPrimary: Colors.white,
      secondary: AndalusianPalette.darkAccentGold,
      onSecondary: AndalusianPalette.darkBg,
      surface: AndalusianPalette.darkSurface,
      onSurface: AndalusianPalette.darkTextPrimary,
      error: Color(0xFFCF6679),
      onError: Colors.black,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      fontFamily: 'Amiri',
      scaffoldBackgroundColor: AndalusianPalette.darkBg,
      canvasColor: AndalusianPalette.darkSurface,
      cardColor: AndalusianPalette.darkSurface,
      hintColor: AndalusianPalette.darkTextSecondary,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: AndalusianPalette.darkTextPrimary),
        bodyMedium: TextStyle(color: AndalusianPalette.darkTextPrimary),
        bodySmall: TextStyle(color: AndalusianPalette.darkTextSecondary),
        titleLarge: TextStyle(color: AndalusianPalette.darkTextPrimary),
        titleMedium: TextStyle(color: AndalusianPalette.darkTextPrimary),
        titleSmall: TextStyle(color: AndalusianPalette.darkTextSecondary),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AndalusianPalette.darkModal,
      ),
      dividerColor: AndalusianPalette.darkBorder,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: AndalusianPalette.darkBg,
        foregroundColor: AndalusianPalette.darkTextPrimary,
        iconTheme: IconThemeData(color: AndalusianPalette.darkAccentGold),
        titleTextStyle: TextStyle(
          fontFamily: 'Amiri',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AndalusianPalette.darkTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AndalusianPalette.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AndalusianPalette.darkBorder, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AndalusianPalette.darkModal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AndalusianPalette.darkSurface,
        indicatorColor: AndalusianPalette.darkPrimary.withValues(alpha: 0.35),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AndalusianPalette.darkAccentGold);
          }
          return const IconThemeData(color: AndalusianPalette.darkTextSecondary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AndalusianPalette.darkAccentGold,
              fontFamily: 'Amiri',
            );
          }
          return const TextStyle(
            fontSize: 12,
            color: AndalusianPalette.darkTextSecondary,
            fontFamily: 'Amiri',
          );
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AndalusianPalette.darkAccentGold;
          }
          return AndalusianPalette.darkTextSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AndalusianPalette.darkPrimary;
          }
          return AndalusianPalette.darkBorder;
        }),
      ),
    );
  }

  static ThemeData light() {
    final scheme = const ColorScheme.light(
      brightness: Brightness.light,
      primary: AndalusianPalette.lightPrimary,
      onPrimary: Colors.white,
      secondary: AndalusianPalette.lightAccentGold,
      onSecondary: Colors.white,
      surface: AndalusianPalette.lightSurface,
      onSurface: AndalusianPalette.lightTextPrimary,
      error: Color(0xFFB00020),
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      fontFamily: 'Amiri',
      scaffoldBackgroundColor: AndalusianPalette.lightBg,
      canvasColor: AndalusianPalette.lightSurface,
      cardColor: AndalusianPalette.lightSurface,
      hintColor: AndalusianPalette.lightTextSecondary,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: AndalusianPalette.lightTextPrimary),
        bodyMedium: TextStyle(color: AndalusianPalette.lightTextPrimary),
        bodySmall: TextStyle(color: AndalusianPalette.lightTextSecondary),
        titleLarge: TextStyle(color: AndalusianPalette.lightTextPrimary),
        titleMedium: TextStyle(color: AndalusianPalette.lightTextPrimary),
        titleSmall: TextStyle(color: AndalusianPalette.lightTextSecondary),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AndalusianPalette.lightModal,
      ),
      dividerColor: AndalusianPalette.lightBorder,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: AndalusianPalette.lightBg,
        foregroundColor: AndalusianPalette.lightTextPrimary,
        iconTheme: IconThemeData(color: AndalusianPalette.lightAccentGold),
        titleTextStyle: TextStyle(
          fontFamily: 'Amiri',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AndalusianPalette.lightTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AndalusianPalette.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AndalusianPalette.lightBorder, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AndalusianPalette.lightModal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AndalusianPalette.lightSurface,
        indicatorColor: AndalusianPalette.lightPrimary.withValues(alpha: 0.2),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AndalusianPalette.lightPrimary);
          }
          return const IconThemeData(color: AndalusianPalette.lightTextSecondary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AndalusianPalette.lightPrimary,
              fontFamily: 'Amiri',
            );
          }
          return const TextStyle(
            fontSize: 12,
            color: AndalusianPalette.lightTextSecondary,
            fontFamily: 'Amiri',
          );
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AndalusianPalette.lightAccentGold;
          }
          return AndalusianPalette.lightTextSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AndalusianPalette.lightPrimary.withValues(alpha: 0.5);
          }
          return AndalusianPalette.lightBorder;
        }),
      ),
    );
  }
}

class ThemeNotifier extends StateNotifier<ThemeMode> {
  ThemeNotifier({ThemeMode initialMode = ThemeMode.light}) : super(initialMode) {
    _loadTheme();
  }

  static const String prefKey = 'app_theme_mode';
  static const String _prefKey = prefKey;

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = prefs.getString(_prefKey);
      if (modeStr == 'light') {
        state = ThemeMode.light;
      } else if (modeStr == 'dark') {
        state = ThemeMode.dark;
      } else {
        state = ThemeMode.light; // Default to Light Mode (Warm Quran Parchment)
      }
    } catch (_) {}
  }

  Future<void> toggleTheme() async {
    final newMode = (state == ThemeMode.dark) ? ThemeMode.light : ThemeMode.dark;
    state = newMode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, newMode == ThemeMode.light ? 'light' : 'dark');
    } catch (_) {}
  }

  Future<void> setTheme(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode == ThemeMode.light ? 'light' : 'dark');
    } catch (_) {}
  }
}

final themeModeProvider = StateNotifierProvider<ThemeNotifier, ThemeMode>(
  (ref) => ThemeNotifier(),
);

class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;

    return IconButton(
      tooltip: isDark ? 'التبديل إلى الوضع النهاري' : 'التبديل إلى الوضع الليلي',
      icon: Icon(
        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        color: isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold,
      ),
      onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(),
    );
  }
}
