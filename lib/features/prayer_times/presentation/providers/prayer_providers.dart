import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/adhan_calculator.dart';
import '../../data/prayer_alarm_scheduler.dart';
import '../../data/prayer_preferences_service.dart';
import '../../domain/prayer_city.dart';
import '../../domain/prayer_settings.dart';
import '../../domain/prayer_slot.dart';

/// المدينة المحفوظة لمواقيت الصلاة (البند 10): الافتراضي صنعاء،
/// وتُحدَّث من شاشة الترحيب عند أول تشغيل.
class PrayerCityNotifier extends StateNotifier<PrayerCity> {
  PrayerCityNotifier() : super(PrayerCity.defaultCity) {
    _load();
  }

  Future<void> _load() async {
    state = await PrayerPreferencesService.getCity();
  }

  Future<void> setCity(PrayerCity city) async {
    state = city;
    await PrayerPreferencesService.saveCity(city);
  }
}

final prayerCityProvider =
    StateNotifierProvider<PrayerCityNotifier, PrayerCity>(
  (ref) => PrayerCityNotifier(),
);

class PrayerSettingsNotifier extends StateNotifier<PrayerCalculationSettings> {
  PrayerSettingsNotifier() : super(const PrayerCalculationSettings()) {
    _load();
  }

  Future<void> _load() async {
    final settings = await PrayerPreferencesService.getCalculationSettings();
    state = settings;
  }

  Future<void> updateSettings(PrayerCalculationSettings newSettings) async {
    state = newSettings;
    await PrayerPreferencesService.saveCalculationSettings(newSettings);
  }
}

final prayerSettingsProvider =
    StateNotifierProvider<PrayerSettingsNotifier, PrayerCalculationSettings>(
  (ref) => PrayerSettingsNotifier(),
);

final adhanCalculatorProvider = Provider<AdhanCalculator>((ref) {
  final settings = ref.watch(prayerSettingsProvider);
  final city = ref.watch(prayerCityProvider);
  return AdhanCalculator(
    method: settings.method,
    madhab: settings.madhab,
    minuteAdjustments: settings.adjustments,
    latitude: city.latitude,
    longitude: city.longitude,
  );
});

final prayerAlarmSchedulerProvider = Provider<PrayerAlarmScheduler>(
  (ref) => PrayerAlarmScheduler(calculator: ref.watch(adhanCalculatorProvider)),
);

final todayPrayersProvider = Provider<List<PrayerSlot>>(
  (ref) => ref.watch(adhanCalculatorProvider).prayersOn(DateTime.now()),
);
