import 'package:adhan/adhan.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/prayer_city.dart';
import '../domain/prayer_settings.dart';
import '../domain/prayer_slot.dart';
import 'adhan_calculator.dart';

class PrayerPreferencesService {
  PrayerPreferencesService._();

  static const String _keyCalcMethod = 'prayer_calc_method';
  static const String _keyMadhab = 'prayer_madhab';
  static const String _keyCityId = 'prayer_city_id';
  static const String _adjustPrefix = 'prayer_adjust_';

  static Future<bool> isPrayerEnabled(PrayerName prayer) async {
    if (!prayer.isAdhanPrayer) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(prayer.preferenceKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setPrayerEnabled(PrayerName prayer, bool enabled) async {
    if (!prayer.isAdhanPrayer) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prayer.preferenceKey, enabled);
    } catch (_) {}
  }

  static Future<Map<PrayerName, bool>> getAllPrayerSettings() async {
    final result = <PrayerName, bool>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final prayer in PrayerName.values) {
        if (prayer.isAdhanPrayer) {
          result[prayer] = prefs.getBool(prayer.preferenceKey) ?? true;
        } else {
          result[prayer] = false;
        }
      }
    } catch (_) {
      for (final prayer in PrayerName.values) {
        result[prayer] = prayer.isAdhanPrayer;
      }
    }
    return result;
  }

  static Future<PrayerCalculationSettings> getCalculationSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final methodName = prefs.getString(_keyCalcMethod);
      CalculationMethod method = CalculationMethod.muslim_world_league;
      if (methodName != null) {
        method = CalculationMethod.values.firstWhere(
          (m) => m.name == methodName,
          orElse: () => CalculationMethod.muslim_world_league,
        );
      }

      final madhabName = prefs.getString(_keyMadhab);
      Madhab madhab = Madhab.shafi;
      if (madhabName != null) {
        madhab = Madhab.values.firstWhere(
          (m) => m.name == madhabName,
          orElse: () => Madhab.shafi,
        );
      }

      final adjustments = <PrayerName, int>{};
      for (final prayer in PrayerName.values) {
        adjustments[prayer] = prefs.getInt('$_adjustPrefix${prayer.name}') ?? 0;
      }

      return PrayerCalculationSettings(
        method: method,
        madhab: madhab,
        adjustments: adjustments,
      );
    } catch (_) {
      return const PrayerCalculationSettings();
    }
  }

  static Future<void> saveCalculationSettings(PrayerCalculationSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyCalcMethod, settings.method.name);
      await prefs.setString(_keyMadhab, settings.madhab.name);
      for (final prayer in PrayerName.values) {
        await prefs.setInt(
          '$_adjustPrefix${prayer.name}',
          settings.adjustments[prayer] ?? 0,
        );
      }
    } catch (_) {}
  }

  /// المدينة المحفوظة لمواقيت الصلاة (صنعاء إن لم يُختر غيرها).
  static Future<PrayerCity> getCity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return PrayerCity.fromId(prefs.getString(_keyCityId));
    } catch (_) {
      return PrayerCity.defaultCity;
    }
  }

  static Future<void> saveCity(PrayerCity city) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyCityId, city.id);
    } catch (_) {}
  }

  static Future<AdhanCalculator> getCalculator() async {
    final settings = await getCalculationSettings();
    final city = await getCity();
    return AdhanCalculator(
      method: settings.method,
      madhab: settings.madhab,
      minuteAdjustments: settings.adjustments,
      latitude: city.latitude,
      longitude: city.longitude,
    );
  }
}
