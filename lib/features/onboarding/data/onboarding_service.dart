import 'package:shared_preferences/shared_preferences.dart';

/// علامة إتمام شاشة الترحيب (البند 10): تُحفظ عند أول تشغيل
/// فيُعرض الترحيب مرة واحدة فقط ولا يعود بعدها.
class OnboardingService {
  OnboardingService._();

  static const String completedKey = 'onboarding_completed';

  static Future<bool> isCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(completedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(completedKey, true);
    } catch (_) {}
  }
}
