import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/services/battery_optimization_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../data/prayer_preferences_service.dart';
import '../../domain/prayer_settings.dart';
import '../../domain/prayer_slot.dart';
import '../providers/prayer_providers.dart';
import 'prayer_calibration_sheet.dart';

class PrayerTimesScreen extends ConsumerStatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  ConsumerState<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends ConsumerState<PrayerTimesScreen> {
  Timer? _timer;
  DateTime _now = DateTime.now();
  Map<PrayerName, bool> _prayerSettings = {
    PrayerName.fajr: true,
    PrayerName.sunrise: false,
    PrayerName.dhuhr: true,
    PrayerName.asr: true,
    PrayerName.maghrib: true,
    PrayerName.isha: true,
  };
  bool _isLoadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAskBatteryExemption());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final settings = await PrayerPreferencesService.getAllPrayerSettings();
    if (mounted) {
      setState(() {
        _prayerSettings = settings;
        _isLoadingSettings = false;
      });
    }
  }

  Future<void> _togglePrayer(PrayerName prayer, bool value) async {
    setState(() {
      _prayerSettings[prayer] = value;
    });
    await PrayerPreferencesService.setPrayerEnabled(prayer, value);
    await ref.read(prayerAlarmSchedulerProvider).schedule7DayPrayerAlarms();

    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? 'تم تفعيل أذان صلاة ${prayer.arabicName}'
              : 'تم كتم أذان صلاة ${prayer.arabicName}',
          style: const TextStyle(fontFamily: 'Amiri'),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _testAdhan() async {
    final notifications = NotificationService.instance;
    await notifications.init();
    // إذن المنبه الدقيق أولاً: بدونه قد يتأخر تنبيه التجربة أو يصل بلا صوت
    // فيسمع سالم «لا شيء» ويظن أن ملف الصوت نفسه معطوب.
    final exactGranted = await notifications.requestExactAlarmPermission();
    final exactScheduled = await notifications.scheduleTestAdhan();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (!exactGranted || !exactScheduled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'المنبه الدقيق غير مفعّل: قد يتأخر الأذان أو يصل بلا صوت. '
            'فعّله من إعدادات النظام: التطبيقات ← ميقات ← المنبّهات والتذكيرات، ثم أعد التجربة.',
            style: TextStyle(fontFamily: 'Amiri'),
          ),
          duration: Duration(seconds: 6),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AndalusianPalette.darkPrimary,
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم جدولة أذان تجريبي خلال 5 ثوانٍ، يمكنك قفل الشاشة للتجربة',
          style: TextStyle(fontFamily: 'Amiri'),
        ),
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AndalusianPalette.darkPrimary,
      ),
    );
  }

  Future<void> _maybeAskBatteryExemption() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!mounted) return;

    // 1. تجاهل تحسين البطارية (كان الرجوع المبكر هنا يتخطى فحص المنبه
    // الدقيق أدناه لمن كان الاستثناء ممنوحاً أصلاً).
    final isExempt = await BatteryOptimizationService.isExempt();
    if (!mounted) return;
    if (!isExempt) {
      final cityName = ref.read(prayerCityProvider).name;
      final allow = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تحسين أداء البطارية', style: TextStyle(fontFamily: 'Amiri')),
          content: Text(
            'لضمان تشغيل الأذان في وقته تماماً في $cityName حتى عند إغلاق التطبيق وقفل الشاشة، '
            'يرجى السماح لميقات بتجاهل تحسين البطارية.',
            style: const TextStyle(fontFamily: 'Amiri'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لاحقاً'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AndalusianPalette.darkPrimary,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('السماح'),
            ),
          ],
        ),
      );

      if (allow == true) {
        await BatteryOptimizationService.requestExemption();
      }
    }

    // 2. إذن المنبه الدقيق (أندرويد 12+): بدونه يسقط الأذان إلى جدولة
    // غير دقيقة فيتأخر أو يصل بلا صوت، ولا يُطلب هذا الإذن عند التشغيل.
    if (!mounted) return;
    if (await NotificationService.instance.isExactAlarmGranted()) return;
    if (!mounted) return;
    final allowExact = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('المنبه الدقيق للأذان', style: TextStyle(fontFamily: 'Amiri')),
        content: const Text(
          'حتى يرفع الأذان في وقته تماماً وبصوته، يحتاج ميقات إذن «المنبّهات والتذكيرات» من النظام. '
          'بدون هذا الإذن قد يتأخر الأذان أو يصلك بلا صوت.',
          style: TextStyle(fontFamily: 'Amiri'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لاحقاً'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AndalusianPalette.darkPrimary,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('فتح الإعدادات'),
          ),
        ],
      ),
    );

    if (allowExact == true) {
      await NotificationService.instance.requestExactAlarmPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prayers = ref.watch(todayPrayersProvider);
    final (nextSlot, remainingDuration) = _resolveNextPrayer(prayers, _now);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AndalusianPalette.darkSurface : AndalusianPalette.lightSurface;
    final borderCol = isDark ? AndalusianPalette.darkBorder : AndalusianPalette.lightBorder;
    final goldCol = isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'مواقيت الصلاة',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on, size: 12, color: goldCol),
                  const SizedBox(width: 4),
                  Text(
                    ref.watch(prayerCityProvider).name,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'ضبط المواقيت (المصلي الذهبي)',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => PrayerCalibrationSheet.show(context),
          ),
          const ThemeToggleButton(),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'الحفظ والمراجعة',
            icon: const Icon(Icons.psychology_outlined),
            onPressed: () => context.push('/hifz'),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'عن المطور',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => context.push('/about-developer'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // بطاقة تعلّم الصلاة: أركان الصلاة وعرض متحرك تفاعلي لخطواتها.
          Card(
            color: goldCol.withValues(alpha: 0.14),
            child: ListTile(
              leading: Icon(Icons.self_improvement_rounded, color: goldCol, size: 32),
              title: const Text(
                'تعلّم الصلاة خطوة بخطوة',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('أركان الصلاة الـ 18 وعرض متحرك تفاعلي للحركات'),
              trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              onTap: () => context.push('/prayer-learning'),
            ),
          ),
          const SizedBox(height: 12),
          // 1. Header Card: Location, Dates & Live Countdown
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderCol, width: 1.2),
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        AndalusianPalette.darkSurface,
                        AndalusianPalette.darkModal,
                      ]
                    : [
                        AndalusianPalette.lightSurface,
                        const Color(0xFFFBF9F4),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // Gregorian & Hijri Dates: Hijri prominent on top
                Text(
                  _formatHijriDate(_now),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Amiri',
                    color: goldCol,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatArabicDate(_now),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // Next prayer: live countdown inside a progress ring
                // showing the elapsed fraction between the previous
                // and the next prayer.
                if (nextSlot != null && remainingDuration != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 124,
                        height: 124,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: _elapsedFraction(prayers, nextSlot, _now),
                                strokeWidth: 8,
                                backgroundColor: borderCol,
                                valueColor: AlwaysStoppedAnimation<Color>(goldCol),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _formatCountdown(remainingDuration),
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Amiri',
                                      color: goldCol,
                                    ),
                                  ),
                                ),
                                Text(
                                  'متبقي',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'الصلاة القادمة',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                              ),
                            ),
                            Text(
                              nextSlot.name.arabicName,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Amiri',
                                color: isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary,
                              ),
                            ),
                            Text(
                              'متبقي على رفع الأذان',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'جاري حساب المواقيت...',
                    style: TextStyle(fontSize: 16, color: goldCol),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Calibration Info Banner (المصلي الذهبي)
          InkWell(
            onTap: () => PrayerCalibrationSheet.show(context),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderCol, width: 1.0),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: goldCol.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.tune_rounded, size: 16, color: goldCol),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'طريقة الحساب: ${PrayerCalculationSettings.methodNameInArabic(ref.watch(prayerSettingsProvider).method)}',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'انقر لضبط وتعديل المواقيت بالدقائق (مثل المصلي الذهبي)',
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_ios_rounded, size: 12, color: goldCol),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 3. Test Adhan Audio Button
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              side: BorderSide(color: goldCol.withValues(alpha: 0.8), width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              backgroundColor: cardBg,
            ),
            icon: Icon(Icons.volume_up_rounded, color: goldCol),
            label: Text(
              'تجربة صوت الأذان (تنبيه بعد 5 ثوانٍ)',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary,
              ),
            ),
            onPressed: _testAdhan,
          ),

          const SizedBox(height: 16),

          // 3b. Qibla Compass Button
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              side: BorderSide(color: goldCol.withValues(alpha: 0.8), width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              backgroundColor: cardBg,
            ),
            icon: Icon(Icons.explore_rounded, color: goldCol),
            label: Text(
              'بوصلة القبلة (تعمل دون إنترنت)',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary,
              ),
            ),
            onPressed: () => context.push('/qibla'),
          ),

          const SizedBox(height: 16),

          // 3. Prayers List (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha)
          ...prayers.map((slot) {
            final isNext = slot == nextSlot;
            final isSunrise = slot.name == PrayerName.sunrise;
            final isEnabled = _prayerSettings[slot.name] ?? true;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: isNext
                    ? (isDark
                        ? AndalusianPalette.darkPrimary.withValues(alpha: 0.2)
                        : AndalusianPalette.lightPrimary.withValues(alpha: 0.12))
                    : cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isNext
                      ? (isDark ? AndalusianPalette.darkPrimary : AndalusianPalette.lightPrimary)
                      : borderCol,
                  width: isNext ? 1.5 : 1.0,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isNext
                        ? (isDark ? AndalusianPalette.darkPrimary : AndalusianPalette.lightPrimary)
                        : (isDark ? AndalusianPalette.darkModal : AndalusianPalette.lightBg),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _iconForPrayer(slot.name),
                    color: isNext
                        ? Colors.white
                        : (isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold),
                    size: 22,
                  ),
                ),
                title: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      slot.name.arabicName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isNext ? FontWeight.bold : FontWeight.w600,
                        color: isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary,
                      ),
                    ),
                    if (isSunrise)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white10 : Colors.black12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'وقت الإشراق',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      )
                    else if (isNext)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: goldCol.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'الصلاة القادمة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: goldCol,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: isSunrise
                    ? Text(
                        'لا يتضمن تنبيهاً صوتياً',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary,
                        ),
                      )
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatPrayerTime(slot.time),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isNext
                            ? goldCol
                            : (isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary),
                      ),
                    ),
                    if (!isSunrise) ...[
                      const SizedBox(width: 6),
                      _isLoadingSettings
                          ? const SizedBox(width: 24, height: 24)
                          : Switch(
                              value: isEnabled,
                              onChanged: (val) => _togglePrayer(slot.name, val),
                            ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Fraction of the interval between the previous prayer and the next one
  /// that has already elapsed (0..1), for the countdown progress ring.
  /// Uses the existing prayer slots only; no new calculation of the times.
  double _elapsedFraction(
      List<PrayerSlot> prayers, PrayerSlot next, DateTime now) {
    if (prayers.isEmpty) return 0;
    final index = prayers.indexOf(next);
    late final DateTime prevTime;
    if (index > 0) {
      prevTime = prayers[index - 1].time;
    } else if (index == 0) {
      // Next is today's Fajr: previous prayer is yesterday's Isha.
      final yesterday = ref
          .read(adhanCalculatorProvider)
          .prayersOn(now.subtract(const Duration(days: 1)));
      final isha = yesterday.where((p) => p.name == PrayerName.isha);
      if (isha.isEmpty) return 0;
      prevTime = isha.first.time;
    } else {
      // Next is tomorrow's Fajr (not in today's list): previous is today's Isha.
      prevTime = prayers.last.time;
    }
    final total = next.time.difference(prevTime).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(prevTime).inSeconds / total).clamp(0.0, 1.0);
  }

  (PrayerSlot?, Duration?) _resolveNextPrayer(List<PrayerSlot> prayers, DateTime now) {
    for (final slot in prayers) {
      if (slot.time.isAfter(now)) {
        return (slot, slot.time.difference(now));
      }
    }
    // If all prayers today completed, next prayer is tomorrow's Fajr
    if (prayers.isNotEmpty) {
      final tomorrowPrayers = ref
          .read(adhanCalculatorProvider)
          .prayersOn(now.add(const Duration(days: 1)));
      final tomorrowFajr = tomorrowPrayers.firstWhere((p) => p.name == PrayerName.fajr);
      return (tomorrowFajr, tomorrowFajr.time.difference(now));
    }
    return (null, null);
  }

  IconData _iconForPrayer(PrayerName prayer) {
    return switch (prayer) {
      PrayerName.fajr => Icons.nights_stay_outlined,
      PrayerName.sunrise => Icons.wb_twilight_rounded,
      PrayerName.dhuhr => Icons.wb_sunny_outlined,
      PrayerName.asr => Icons.cloud_outlined,
      PrayerName.maghrib => Icons.wb_twilight_outlined,
      PrayerName.isha => Icons.bedtime_outlined,
    };
  }

  String _formatPrayerTime(DateTime t) {
    final hour = t.hour;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'م' : 'ص';
    final standardHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    return '$standardHour:$minute $period';
  }

  String _formatCountdown(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String _formatArabicDate(DateTime date) {
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
    ];
    const weekdays = [
      'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'
    ];
    return '${weekdays[date.weekday - 1]}، ${date.day} ${months[date.month - 1]} ${date.year}م';
  }

  String _formatHijriDate(DateTime date) {
    // Astronomical calculation for Hijri date
    int day = date.day;
    int month = date.month;
    int year = date.year;

    if (month < 3) {
      year -= 1;
      month += 12;
    }

    final a = (year / 100).floor();
    final b = 2 - a + (a / 4).floor();
    final jd = (365.25 * (year + 4716)).floor() + (30.6001 * (month + 1)).floor() + day + b - 1524;

    final l = jd - 1948440 + 10632;
    final n = ((l - 1) / 10631).floor();
    final l2 = l - 10631 * n + 354;
    final j = ((10985 - l2) / 5316).floor() * ((50 * l2) / 17719).floor() +
        ((l2 / 5670).floor()) * ((43 * l2) / 15238).floor();
    final l3 = l2 - ((30 - j) / 15).floor() * ((17719 * j) / 50).floor() -
        ((j / 16).floor()) * ((15238 * j) / 43).floor() + 29;
    final m = ((24 * l3) / 709).floor();
    final d = l3 - ((709 * m) / 24).floor();
    final y = 30 * n + j - 30;

    const hijriMonths = [
      'محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
      'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'
    ];

    final monthName = (m >= 1 && m <= 12) ? hijriMonths[m - 1] : '';
    return '$d $monthName $y هـ';
  }
}
