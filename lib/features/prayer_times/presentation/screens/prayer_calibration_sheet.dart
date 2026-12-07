import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/adhan_calculator.dart';
import '../../domain/prayer_settings.dart';
import '../../domain/prayer_slot.dart';
import '../providers/prayer_providers.dart';

/// Bottom sheet dialog for calibrating prayer times exactly like "Al-Mosally Al-Dhahabi" (المصلي الذهبي).
/// Allows choosing calculation method, Madhab, and per-prayer minute adjustments with a live preview.
class PrayerCalibrationSheet extends ConsumerStatefulWidget {
  const PrayerCalibrationSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PrayerCalibrationSheet(),
    );
  }

  @override
  ConsumerState<PrayerCalibrationSheet> createState() => _PrayerCalibrationSheetState();
}

class _PrayerCalibrationSheetState extends ConsumerState<PrayerCalibrationSheet> {
  late CalculationMethod _selectedMethod;
  late Madhab _selectedMadhab;
  late Map<PrayerName, int> _adjustments;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    final currentSettings = ref.read(prayerSettingsProvider);
    _selectedMethod = currentSettings.method;
    _selectedMadhab = currentSettings.madhab;
    _adjustments = Map<PrayerName, int>.from(currentSettings.adjustments);
    _isInitialized = true;
  }

  void _updateOffset(PrayerName prayer, int delta) {
    setState(() {
      final current = _adjustments[prayer] ?? 0;
      final next = (current + delta).clamp(-60, 60);
      _adjustments[prayer] = next;
    });
  }

  void _resetToDefault() {
    setState(() {
      _selectedMethod = CalculationMethod.muslim_world_league;
      _selectedMadhab = Madhab.shafi;
      _adjustments = {
        for (final p in PrayerName.values) p: 0,
      };
    });
  }

  Future<void> _saveAndApply() async {
    final newSettings = PrayerCalculationSettings(
      method: _selectedMethod,
      madhab: _selectedMadhab,
      adjustments: _adjustments,
    );

    await ref.read(prayerSettingsProvider.notifier).updateSettings(newSettings);
    await ref.read(prayerAlarmSchedulerProvider).schedule7DayPrayerAlarms();

    if (!mounted) return;
    Navigator.of(context).pop();

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'تم حفظ وضبط مواقيت الصلاة وتحديث الأذان بنجاح (وفق إعدادات المصلي)',
          style: TextStyle(fontFamily: 'Amiri'),
        ),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AndalusianPalette.darkPrimary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AndalusianPalette.darkSurface : AndalusianPalette.lightSurface;
    final modalBg = isDark ? AndalusianPalette.darkModal : AndalusianPalette.lightModal;
    final goldCol = isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold;
    final primaryCol = isDark ? AndalusianPalette.darkPrimary : AndalusianPalette.lightPrimary;
    final borderCol = isDark ? AndalusianPalette.darkBorder : AndalusianPalette.lightBorder;
    final textPrimary = isDark ? AndalusianPalette.darkTextPrimary : AndalusianPalette.lightTextPrimary;
    final textSecondary = isDark ? AndalusianPalette.darkTextSecondary : AndalusianPalette.lightTextSecondary;

    // Live preview calculation with currently picked settings,
    // for the currently selected city.
    final city = ref.watch(prayerCityProvider);
    final previewCalculator = AdhanCalculator(
      method: _selectedMethod,
      madhab: _selectedMadhab,
      minuteAdjustments: _adjustments,
      latitude: city.latitude,
      longitude: city.longitude,
    );
    final previewPrayers = previewCalculator.prayersOn(DateTime.now());

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: borderCol, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: borderCol,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: goldCol.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.tune_rounded, color: goldCol, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ضبط المواقيت (المصلي الذهبي)',
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        'تخصيص طريقة الحساب والتعديل اليدوي بالدقائق (${city.name})',
                        style: TextStyle(
                          fontSize: 11,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Scrollable Settings Content
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 1. Calculation Method Card
                _buildSectionHeader(
                  icon: Icons.calendar_month_rounded,
                  title: 'طريقة الحساب الفلكية',
                  goldCol: goldCol,
                  textPrimary: textPrimary,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: modalBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderCol),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<CalculationMethod>(
                      isExpanded: true,
                      value: _selectedMethod,
                      dropdownColor: modalBg,
                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: goldCol),
                      items: [
                        CalculationMethod.muslim_world_league,
                        CalculationMethod.umm_al_qura,
                        CalculationMethod.egyptian,
                        CalculationMethod.karachi,
                      ].map((method) {
                        return DropdownMenuItem<CalculationMethod>(
                          value: method,
                          child: Text(
                            PrayerCalculationSettings.methodNameInArabic(method),
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 13,
                              fontWeight: _selectedMethod == method
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: _selectedMethod == method ? goldCol : textPrimary,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (newMethod) {
                        if (newMethod != null) {
                          setState(() => _selectedMethod = newMethod);
                        }
                      },
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // 2. Madhab Card
                _buildSectionHeader(
                  icon: Icons.balance_rounded,
                  title: 'المذهب الفقهي (صلاة العصر)',
                  goldCol: goldCol,
                  textPrimary: textPrimary,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildMadhabOption(
                        title: 'الجمهور (الشافعي)',
                        subtitle: 'مذهب معظم أهل اليمن',
                        selected: _selectedMadhab == Madhab.shafi,
                        onTap: () => setState(() => _selectedMadhab = Madhab.shafi),
                        primaryCol: primaryCol,
                        modalBg: modalBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMadhabOption(
                        title: 'الحنفي',
                        subtitle: 'ظل المثلين',
                        selected: _selectedMadhab == Madhab.hanafi,
                        onTap: () => setState(() => _selectedMadhab = Madhab.hanafi),
                        primaryCol: primaryCol,
                        modalBg: modalBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 3. Per-Prayer Minute Adjustments with Live Time Preview
                _buildSectionHeader(
                  icon: Icons.timer_outlined,
                  title: 'التعديل اليدوي بالدقائق (المعاينة الحية)',
                  goldCol: goldCol,
                  textPrimary: textPrimary,
                ),
                const SizedBox(height: 4),
                Text(
                  'يمكنك إضافة أو إنقاص دقائق لمطابقة أذان مساجد حيك أو تطبيق المصلي تماماً:',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
                const SizedBox(height: 10),

                ...previewPrayers.map((slot) {
                  final offset = _adjustments[slot.name] ?? 0;
                  final timeStr = _formatSlotTime(slot.time);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: modalBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: offset != 0 ? goldCol.withValues(alpha: 0.5) : borderCol,
                        width: offset != 0 ? 1.2 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        // Prayer Name
                        SizedBox(
                          width: 80,
                          child: Text(
                            slot.name.arabicName,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                        ),

                        // Calculated Live Time
                        Expanded(
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: primaryCol.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              timeStr,
                              style: TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: goldCol,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // Stepper: [-] [offset] [+]
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline, size: 22),
                          color: offset < 0 ? Colors.redAccent : textSecondary,
                          onPressed: () => _updateOffset(slot.name, -1),
                          tooltip: 'إنقاص دقيقة',
                        ),
                        Container(
                          constraints: const BoxConstraints(minWidth: 46),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: offset == 0
                                ? Colors.transparent
                                : (offset > 0
                                    ? primaryCol.withValues(alpha: 0.25)
                                    : Colors.red.withValues(alpha: 0.2)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            offset == 0
                                ? '0 د'
                                : (offset > 0 ? '+$offset د' : '$offset د'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: offset == 0 ? textSecondary : textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline, size: 22),
                          color: offset > 0 ? primaryCol : textSecondary,
                          onPressed: () => _updateOffset(slot.name, 1),
                          tooltip: 'زيادة دقيقة',
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),

          const Divider(height: 1),

          // Action Buttons
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    side: BorderSide(color: borderCol),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('استعادة الافتراضي', style: TextStyle(fontFamily: 'Amiri', fontSize: 13)),
                  onPressed: _resetToDefault,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryCol,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: const Text(
                      'حفظ وتطبيق المواقيت',
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    onPressed: _saveAndApply,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required Color goldCol,
    required Color textPrimary,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: goldCol),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildMadhabOption({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
    required Color primaryCol,
    required Color modalBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? primaryCol.withValues(alpha: 0.15) : modalBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? primaryCol : borderCol,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 16,
                  color: selected ? primaryCol : textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 10, color: textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  String _formatSlotTime(DateTime time) {
    final hour = time.hour;
    final minute = time.minute;
    final period = hour >= 12 ? 'م' : 'ص';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final displayMinute = minute.toString().padLeft(2, '0');
    return '$displayHour:$displayMinute $period';
  }
}
