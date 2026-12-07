import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';

/// موقع محفوظ لحساب القبلة (خط العرض/الطول + اتجاه القبلة المحسوب).
class QiblaLocation {
  const QiblaLocation({
    required this.latitude,
    required this.longitude,
    required this.bearing,
    required this.isDefault,
    this.savedAt,
  });

  final double latitude;
  final double longitude;

  /// اتجاه القبلة بالدرجات (0-360) من الشمال باتجاه عقارب الساعة.
  final double bearing;

  /// true إن كان الموقع الافتراضي (صنعاء) لعدم توفر موقع محفوظ.
  final bool isDefault;
  final DateTime? savedAt;
}

/// نتيجة طلب الموقع من الجهاز.
enum QiblaLocationStatus {
  /// تم الحصول على الموقع وحُفظ.
  ok,

  /// خدمة الموقع مغلقة في الجهاز.
  serviceDisabled,

  /// رفض المستخدم الإذن (يمكن إعادة الطلب).
  denied,

  /// رفض دائم — لا بد من فتح إعدادات التطبيق.
  deniedForever,

  /// تعذّر تحديد الموقع لسبب آخر.
  failed,
}

/// حساب اتجاه القبلة محلياً (بلا إنترنت) وحفظ موقع المستخدم.
///
/// يستخدم إحداثيات الكعبة المشرفة (21.4225°، 39.8262°) وصيغة
/// great-circle bearing. يُحفظ آخر موقع معروف في SharedPreferences
/// فيعمل اتجاه القبلة أوفلاين عند كل فتح، ويُستخدم موقع صنعاء
/// الافتراضي (إحداثيات مواقيت الصلاة نفسها) إن لم يوجد موقع محفوظ.
class QiblaService {
  QiblaService._();
  static final QiblaService instance = QiblaService._();

  static const double _kaabaLatitude = 21.4225;
  static const double _kaabaLongitude = 39.8262;

  static const String _latKey = 'qibla_saved_latitude_v1';
  static const String _lonKey = 'qibla_saved_longitude_v1';
  static const String _savedAtKey = 'qibla_saved_at_v1';

  /// اتجاه القبلة بالدرجات من موقع ([latitude]، [longitude]).
  /// خالص (Pure Dart) — يُختبر دون جهاز أو إنترنت.
  static double calculateBearing(double latitude, double longitude) {
    final lat1 = latitude * math.pi / 180;
    final lat2 = _kaabaLatitude * math.pi / 180;
    final deltaLon = (_kaabaLongitude - longitude) * math.pi / 180;

    final y = math.sin(deltaLon);
    final x = math.cos(lat1) * math.tan(lat2) -
        math.sin(lat1) * math.cos(deltaLon);
    final bearing = math.atan2(y, x) * 180 / math.pi;
    return (bearing + 360) % 360;
  }

  /// المسافة إلى الكعبة بالكيلومترات (Haversine).
  static double distanceToKaabaKm(double latitude, double longitude) {
    const earthRadiusKm = 6371.0;
    final lat1 = latitude * math.pi / 180;
    final lat2 = _kaabaLatitude * math.pi / 180;
    final dLat = lat2 - lat1;
    final dLon = (_kaabaLongitude - longitude) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * earthRadiusKm * math.asin(math.sqrt(a));
  }

  /// آخر موقع محفوظ، أو الموقع الافتراضي (صنعاء) إن لم يوجد.
  Future<QiblaLocation> getSavedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latKey);
    final lon = prefs.getDouble(_lonKey);
    if (lat != null && lon != null) {
      final savedAtMillis = prefs.getInt(_savedAtKey);
      return QiblaLocation(
        latitude: lat,
        longitude: lon,
        bearing: calculateBearing(lat, lon),
        isDefault: false,
        savedAt: savedAtMillis == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(savedAtMillis),
      );
    }
    return QiblaLocation(
      latitude: AppConstants.sanaaLatitude,
      longitude: AppConstants.sanaaLongitude,
      bearing: calculateBearing(
        AppConstants.sanaaLatitude,
        AppConstants.sanaaLongitude,
      ),
      isDefault: true,
    );
  }

  /// يطلب الموقع الحالي من الجهاز (بإذن المستخدم) ويحفظه.
  ///
  /// لا يُستدعى تلقائياً عند كل فتح؛ فقط عند فتح البوصلة أول مرة
  /// بلا موقع محفوظ، أو عند ضغط «تحديث موقعي».
  Future<(QiblaLocationStatus, QiblaLocation?)> requestAndSaveLocation() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return (QiblaLocationStatus.denied, null);
      }
      if (permission == LocationPermission.deniedForever) {
        return (QiblaLocationStatus.deniedForever, null);
      }
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return (QiblaLocationStatus.serviceDisabled, null);
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final location = QiblaLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        bearing: calculateBearing(position.latitude, position.longitude),
        isDefault: false,
        savedAt: DateTime.now(),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_latKey, position.latitude);
      await prefs.setDouble(_lonKey, position.longitude);
      await prefs.setInt(
        _savedAtKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      return (QiblaLocationStatus.ok, location);
    } catch (e) {
      debugPrint('QiblaService: location failed: $e');
      return (QiblaLocationStatus.failed, null);
    }
  }

  /// يفتح إعدادات التطبيق (للإذن المرفوض نهائياً).
  Future<void> openAppSettings() => Geolocator.openAppSettings();
}
