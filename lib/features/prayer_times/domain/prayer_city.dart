import '../../../core/constants/app_constants.dart';

/// مدينة تُحسب مواقيت الصلاة على إحداثياتها (البند 10).
///
/// الافتراضي صنعاء كما كان التطبيق منذ البداية، فيبقى سلوك
/// المواقيت مطابقاً تماماً لمن لم يختر مدينة أخرى.
class PrayerCity {
  const PrayerCity({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  /// معرّف ثابت يُحفظ في SharedPreferences.
  final String id;

  /// الاسم المعروض (صنعاء تظهر «العاصمة صنعاء» كما في التطبيق).
  final String name;

  final double latitude;
  final double longitude;

  static const PrayerCity sanaa = PrayerCity(
    id: 'sanaa',
    name: 'العاصمة صنعاء',
    latitude: AppConstants.sanaaLatitude,
    longitude: AppConstants.sanaaLongitude,
  );

  static const List<PrayerCity> cities = [
    sanaa,
    PrayerCity(id: 'aden', name: 'عدن', latitude: 12.7855, longitude: 45.0187),
    PrayerCity(id: 'taiz', name: 'تعز', latitude: 13.5786, longitude: 44.0219),
    PrayerCity(
        id: 'hodeidah', name: 'الحديدة', latitude: 14.7979, longitude: 42.9533),
    PrayerCity(id: 'ibb', name: 'إب', latitude: 13.9667, longitude: 44.1667),
    PrayerCity(
        id: 'mukalla', name: 'المكلا', latitude: 14.5412, longitude: 49.1247),
    PrayerCity(id: 'dhamar', name: 'ذمار', latitude: 14.5426, longitude: 44.4019),
    PrayerCity(id: 'saada', name: 'صعدة', latitude: 16.9407, longitude: 43.7610),
    PrayerCity(id: 'marib', name: 'مأرب', latitude: 15.4218, longitude: 45.3260),
    PrayerCity(id: 'sayun', name: 'سيئون', latitude: 15.9615, longitude: 48.7888),
  ];

  /// المدينة الافتراضية: صنعاء.
  static const PrayerCity defaultCity = sanaa;

  /// يعيد المدينة بالمعرّف، أو صنعاء عند معرّف غير معروف.
  static PrayerCity fromId(String? id) => cities.firstWhere(
        (city) => city.id == id,
        orElse: () => defaultCity,
      );
}
