import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/prayer_times/data/adhan_calculator.dart';
import 'package:miqat/features/prayer_times/domain/prayer_city.dart';

void main() {
  test('المدينة الافتراضية صنعاء بإحداثياتها المعروفة', () {
    expect(PrayerCity.defaultCity, PrayerCity.sanaa);
    expect(PrayerCity.defaultCity.id, 'sanaa');
    expect(PrayerCity.defaultCity.name, 'العاصمة صنعاء');
    expect(PrayerCity.defaultCity.latitude, 15.3694);
    expect(PrayerCity.defaultCity.longitude, 44.1910);
  });

  test('fromId يعيد صنعاء عند معرّف غير معروف أو فارغ', () {
    expect(PrayerCity.fromId(null), PrayerCity.sanaa);
    expect(PrayerCity.fromId('nowhere'), PrayerCity.sanaa);
    expect(PrayerCity.fromId('aden').name, 'عدن');
  });

  test('قائمة المدن يمنية وكل إحداثياتها داخل اليمن', () {
    expect(PrayerCity.cities.length, greaterThanOrEqualTo(5));
    expect(PrayerCity.cities.map((c) => c.id).toSet().length,
        PrayerCity.cities.length);
    for (final city in PrayerCity.cities) {
      expect(city.latitude, inInclusiveRange(12.0, 17.5));
      expect(city.longitude, inInclusiveRange(42.0, 55.0));
    }
  });

  test('حاسبة الأذان بإحداثيات عدن تختلف عن صنعاء', () {
    final day = DateTime(2026, 12, 7);
    final sanaa = const AdhanCalculator().prayersOn(day);
    final aden = const AdhanCalculator(
      latitude: 12.7855,
      longitude: 45.0187,
    ).prayersOn(day);
    expect(sanaa.length, 6);
    expect(aden.length, 6);
    final anyDifferent = [
      for (var i = 0; i < 6; i++)
        sanaa[i].time.compareTo(aden[i].time) != 0,
    ].any((different) => different);
    expect(anyDifferent, isTrue);
  });

  test('حاسبة الأذان الافتراضية مطابقة لحاسبة صنعاء', () {
    final day = DateTime(2026, 12, 7);
    final defaultCalc = const AdhanCalculator().prayersOn(day);
    final sanaaCalc = AdhanCalculator(
      latitude: PrayerCity.sanaa.latitude,
      longitude: PrayerCity.sanaa.longitude,
    ).prayersOn(day);
    for (var i = 0; i < 6; i++) {
      expect(defaultCalc[i].time, sanaaCalc[i].time);
    }
  });
}
