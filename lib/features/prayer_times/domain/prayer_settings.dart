import 'package:adhan/adhan.dart';

import 'prayer_slot.dart';

/// Configuration settings for calculating offline prayer times.
/// Compatible with Al-Mosally (المصلي الذهبي) calculation parameters.
class PrayerCalculationSettings {
  const PrayerCalculationSettings({
    this.method = CalculationMethod.muslim_world_league,
    this.madhab = Madhab.shafi,
    this.adjustments = const {
      PrayerName.fajr: 0,
      PrayerName.sunrise: 0,
      PrayerName.dhuhr: 0,
      PrayerName.asr: 0,
      PrayerName.maghrib: 0,
      PrayerName.isha: 0,
    },
  });

  final CalculationMethod method;
  final Madhab madhab;
  final Map<PrayerName, int> adjustments;

  int adjustmentFor(PrayerName prayer) => adjustments[prayer] ?? 0;

  PrayerCalculationSettings copyWith({
    CalculationMethod? method,
    Madhab? madhab,
    Map<PrayerName, int>? adjustments,
  }) {
    return PrayerCalculationSettings(
      method: method ?? this.method,
      madhab: madhab ?? this.madhab,
      adjustments: adjustments ?? this.adjustments,
    );
  }

  static String methodNameInArabic(CalculationMethod method) {
    switch (method) {
      case CalculationMethod.muslim_world_league:
        return 'رابطة العالم الإسلامي (الأدق لليمن وصنعاء)';
      case CalculationMethod.umm_al_qura:
        return 'جامعة أم القرى (مكة المكرمة)';
      case CalculationMethod.egyptian:
        return 'الهيئة المصرية العامة للمساحة';
      case CalculationMethod.karachi:
        return 'جامعة العلوم الإسلامية بكراتشي';
      default:
        return method.name;
    }
  }

  static String madhabNameInArabic(Madhab madhab) {
    switch (madhab) {
      case Madhab.shafi:
        return 'الشافعي / الحنبلي / المالكي (الجمهور)';
      case Madhab.hanafi:
        return 'الحنفي';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrayerCalculationSettings &&
          runtimeType == other.runtimeType &&
          method == other.method &&
          madhab == other.madhab &&
          _mapsEqual(adjustments, other.adjustments);

  @override
  int get hashCode => Object.hash(
        method,
        madhab,
        Object.hashAll(adjustments.entries.map((e) => Object.hash(e.key, e.value))),
      );

  static bool _mapsEqual(Map<PrayerName, int> a, Map<PrayerName, int> b) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (a[key] != b[key]) return false;
    }
    return true;
  }
}
