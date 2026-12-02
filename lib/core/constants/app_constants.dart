class AppConstants {
  AppConstants._();

  // Sana'a, Yemen coordinates. Prayer times are computed offline for Sana'a.
  static const double sanaaLatitude = 15.3694;
  static const double sanaaLongitude = 44.1910;
  static const String sanaaTimezone = 'Asia/Aden';
  static const String locationName = 'العاصمة صنعاء';

  // Backward compatibility alias
  static const double meccaLatitude = sanaaLatitude;
  static const double meccaLongitude = sanaaLongitude;

  static const int postPrayerDelayMinutes = 15;
  static const String adhkarRoute = '/adhkar';
  static const String prayerTimesRoute = '/';
}
