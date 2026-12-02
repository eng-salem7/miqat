import 'package:adhan/adhan.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/prayer_slot.dart';

/// Offline prayer-time calculation for Sana'a, Yemen. No network calls.
/// Supports calculation methods (MWL, Umm Al-Qura, Egyptian, etc.), Madhabs,
/// and per-prayer minute adjustments matching Al-Mosally (المصلي الذهبي).
class AdhanCalculator {
  const AdhanCalculator({
    this.method = CalculationMethod.muslim_world_league,
    this.madhab = Madhab.shafi,
    this.minuteAdjustments = const {},
  });

  final CalculationMethod method;
  final Madhab madhab;
  final Map<PrayerName, int> minuteAdjustments;

  List<PrayerSlot> prayersOn(DateTime day) {
    final coordinates = Coordinates(
      AppConstants.sanaaLatitude,
      AppConstants.sanaaLongitude,
    );
    final parameters = method.getParameters();
    parameters.madhab = madhab;

    final times = PrayerTimes(coordinates, DateComponents.from(day), parameters);

    DateTime adjust(DateTime original, PrayerName prayer) {
      final offset = minuteAdjustments[prayer] ?? 0;
      return original.toLocal().add(Duration(minutes: offset));
    }

    return [
      PrayerSlot(name: PrayerName.fajr, time: adjust(times.fajr, PrayerName.fajr)),
      PrayerSlot(name: PrayerName.sunrise, time: adjust(times.sunrise, PrayerName.sunrise)),
      PrayerSlot(name: PrayerName.dhuhr, time: adjust(times.dhuhr, PrayerName.dhuhr)),
      PrayerSlot(name: PrayerName.asr, time: adjust(times.asr, PrayerName.asr)),
      PrayerSlot(name: PrayerName.maghrib, time: adjust(times.maghrib, PrayerName.maghrib)),
      PrayerSlot(name: PrayerName.isha, time: adjust(times.isha, PrayerName.isha)),
    ];
  }
}
