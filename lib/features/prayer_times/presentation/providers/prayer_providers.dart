import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/adhan_calculator.dart';
import '../../data/prayer_alarm_scheduler.dart';
import '../../data/prayer_preferences_service.dart';
import '../../domain/prayer_settings.dart';
import '../../domain/prayer_slot.dart';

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
  return AdhanCalculator(
    method: settings.method,
    madhab: settings.madhab,
    minuteAdjustments: settings.adjustments,
  );
});

final prayerAlarmSchedulerProvider = Provider<PrayerAlarmScheduler>(
  (ref) => PrayerAlarmScheduler(calculator: ref.watch(adhanCalculatorProvider)),
);

final todayPrayersProvider = Provider<List<PrayerSlot>>(
  (ref) => ref.watch(adhanCalculatorProvider).prayersOn(DateTime.now()),
);
