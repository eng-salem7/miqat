import '../domain/dhikr.dart';

/// Post-prayer adhkar and istighfar. Verify wording against your preferred source before release.
const List<Dhikr> adhkarList = [
  Dhikr(label: 'الاستغفار', text: 'أَسْتَغْفِرُ اللهَ', target: 3),
  Dhikr(
    label: 'اللهم أنت السلام',
    text: 'اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ',
    target: 1,
  ),
  Dhikr(
    label: 'التهليل',
    text: 'لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ',
    target: 1,
  ),
  Dhikr(label: 'التسبيح', text: 'سُبْحَانَ اللهِ', target: 33),
  Dhikr(label: 'التحميد', text: 'الْحَمْدُ لِلَّهِ', target: 33),
  Dhikr(label: 'التكبير', text: 'اللهُ أَكْبَرُ', target: 34),
  Dhikr(label: 'آية الكرسي', text: 'اقرأ آية الكرسي من المصحف', target: 1),
];
