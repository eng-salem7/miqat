enum PrayerName {
  fajr,
  sunrise,
  dhuhr,
  asr,
  maghrib,
  isha,
}

extension PrayerNameX on PrayerName {
  String get arabicName => switch (this) {
        PrayerName.fajr => 'الفجر',
        PrayerName.sunrise => 'الشروق',
        PrayerName.dhuhr => 'الظهر',
        PrayerName.asr => 'العصر',
        PrayerName.maghrib => 'المغرب',
        PrayerName.isha => 'العشاء',
      };

  bool get isAdhanPrayer => this != PrayerName.sunrise;

  String get preferenceKey => 'prayer_alarm_enabled_$name';
}

class PrayerSlot {
  const PrayerSlot({required this.name, required this.time});

  final PrayerName name;

  /// Absolute instant, converted to the device's local time for display.
  final DateTime time;
}
