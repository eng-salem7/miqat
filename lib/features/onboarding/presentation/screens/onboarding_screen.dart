import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../../app/router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import '../../../../core/services/audio_download_service.dart';
import '../../../hifz/data/arabic_speech_pack_service.dart';
import '../../../hifz/data/tasmee_speech_settings.dart';
import '../../../prayer_times/domain/prayer_city.dart';
import '../../../prayer_times/domain/prayer_settings.dart';
import '../../../prayer_times/presentation/providers/prayer_providers.dart';
import '../../../quran/data/quran_audio_service.dart';
import '../../../quran/domain/quran_text.dart';
import '../../data/onboarding_service.dart';

/// شاشة الترحيب عند أول تشغيل فقط (البند 10).
///
/// أربع خطوات بسيطة: ترحيب، ثم اختيار المدينة للمواقيت (صنعاء
/// افتراضياً)، ثم المذهب وطريقة الحساب، ثم تنزيل الحزم الأساسية
/// مرة واحدة. زر «تخطٍّ» في كل خطوة، وزر «ابدأ» في النهاية يفتح
/// التطبيق. تُحفظ علامة الإتمام فلا تعود الشاشة بعدها.
///
/// التنزيل غير إجباري أبداً: خطوة الحزم تعرض حالة الحزمة العربية
/// وتفتح صفحة تنزيلها الرسمية في إعدادات النظام (الآلية الموجودة
/// أصلاً في [ArabicSpeechPackService])، وتنزيل السور القصيرة
/// يستخدم [QuranAudioService.downloadSurah] نفسه الذي يستخدمه
/// مدير الصوت — فمن يتخطى يستطيع تنزيل كل شيء لاحقاً من التطبيق.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _totalSteps = 4;

  /// السور الأساسية للاستماع دون إنترنت: السور القصيرة من الفيل
  /// إلى الناس (١٠ سور) بصوت مشاري العفاسي؛ الفاتحة مدمجة أصلاً.
  static const List<int> _essentialSurahs = [
    105, 106, 107, 108, 109, 110, 111, 112, 113, 114,
  ];

  int _step = 0;

  late PrayerCity _selectedCity;
  late CalculationMethod _selectedMethod;
  late Madhab _selectedMadhab;

  ArabicPackStatus _packStatus = ArabicPackStatus.unknown;
  bool _packChecking = false;
  final stt.SpeechToText _speech = stt.SpeechToText();

  final Set<int> _downloadedSurahs = {};
  bool _downloadingAudio = false;
  double _audioProgress = 0;
  String? _audioStatus;

  @override
  void initState() {
    super.initState();
    _selectedCity = ref.read(prayerCityProvider);
    final settings = ref.read(prayerSettingsProvider);
    _selectedMethod = settings.method;
    _selectedMadhab = settings.madhab;
  }

  Future<void> _finish() async {
    await OnboardingService.markCompleted();
    onboardingCompleted = true;
    if (!mounted) return;
    context.go('/');
  }

  /// «تخطٍّ»: في الترحيب وفي خطوة التنزيل ينهي الترحيب كله،
  /// وفي الخطوتين الوسطيين ينتقل للخطوة التالية مع بقاء الافتراضي.
  Future<void> _skip() async {
    if (_step == 0 || _step == _totalSteps - 1) {
      await _finish();
      return;
    }
    setState(() => _step++);
    if (_step == _totalSteps - 1) {
      _checkPack();
      _refreshEssentialStatus();
    }
  }

  Future<void> _goNext() async {
    if (_step == 1) {
      await ref.read(prayerCityProvider.notifier).setCity(_selectedCity);
    } else if (_step == 2) {
      final current = ref.read(prayerSettingsProvider);
      await ref.read(prayerSettingsProvider.notifier).updateSettings(
            current.copyWith(
              method: _selectedMethod,
              madhab: _selectedMadhab,
            ),
          );
      await ref.read(prayerAlarmSchedulerProvider).schedule7DayPrayerAlarms();
    }
    if (!mounted) return;
    if (_step == _totalSteps - 1) {
      await _finish();
      return;
    }
    setState(() => _step++);
    if (_step == _totalSteps - 1) {
      _checkPack();
      _refreshEssentialStatus();
    }
  }

  /// يفحص حالة الحزمة العربية بالآلية نفسها التي يستخدمها التسميع:
  /// وجود لغة عربية في locales() لدى speech_to_text.
  Future<void> _checkPack() async {
    if (_packChecking) return;
    _packChecking = true;
    if (mounted) {
      setState(() => _packStatus = ArabicPackStatus.checking);
    }
    try {
      // التهيئة وجلب اللغات بمهلتين: بلا مهلة تعلّق حالة الحزمة
      // على «جارٍ الفحص» إلى الأبد إن لم تردّ خدمة التعرف.
      var initTimedOut = false;
      final available = await TasmeeSpeechSettings.withTimeout<bool>(
        _speech.initialize(),
        TasmeeSpeechSettings.initTimeout,
        () {
          initTimedOut = true;
          return false;
        },
      );
      if (!mounted) return;
      if (initTimedOut) {
        setState(() => _packStatus = ArabicPackStatus.unknown);
        return;
      }
      if (!available) {
        setState(() => _packStatus = ArabicPackStatus.unsupported);
        return;
      }
      var localesTimedOut = false;
      final locales =
          await TasmeeSpeechSettings.withTimeout<List<stt.LocaleName>>(
        _speech.locales(),
        TasmeeSpeechSettings.localesTimeout,
        () {
          localesTimedOut = true;
          return const <stt.LocaleName>[];
        },
      );
      if (!mounted) return;
      if (localesTimedOut) {
        setState(() => _packStatus = ArabicPackStatus.unknown);
        return;
      }
      final hasArabic =
          locales.any((locale) => locale.localeId.startsWith('ar'));
      if (!mounted) return;
      setState(() => _packStatus = ArabicSpeechPackService.instance
          .statusFrom(speechAvailable: true, hasArabic: hasArabic));
    } catch (_) {
      if (mounted) {
        setState(() => _packStatus = ArabicPackStatus.unknown);
      }
    } finally {
      _packChecking = false;
    }
  }

  Future<void> _openPackDownload() async {
    final opened =
        await ArabicSpeechPackService.instance.openDownloadSettings();
    if (!mounted) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذّر فتح صفحة التنزيل تلقائياً — افتحها يدوياً: '
            '${ArabicSpeechPackService.manualSettingsPath}',
          ),
        ),
      );
    }
  }

  Future<void> _refreshEssentialStatus() async {
    final downloaded = <int>{};
    for (final number in _essentialSurahs) {
      if (await QuranAudioService.instance.isSurahDownloaded(number)) {
        downloaded.add(number);
      }
    }
    if (!mounted) return;
    setState(() {
      _downloadedSurahs
        ..clear()
        ..addAll(downloaded);
      if (downloaded.length == _essentialSurahs.length) {
        _audioStatus = 'السور القصيرة كلها جاهزة دون إنترنت';
      }
    });
  }

  /// تنزيل السور القصيرة مرة واحدة بالآلية الموجودة في
  /// [QuranAudioService]؛ السور المنزّلة تُتخطى، وأي فشل في سورة
  /// لا يوقف الباقي ولا يمنع الدخول للتطبيق.
  Future<void> _downloadEssentialAudio() async {
    if (_downloadingAudio) return;
    final online = await AudioDownloadService.instance.hasNetwork();
    if (!mounted) return;
    if (!online) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يوجد اتصال بالإنترنت — يمكنك التخطي وتنزيل السور لاحقاً من مدير الصوت',
          ),
        ),
      );
      return;
    }
    final remaining = _essentialSurahs
        .where((number) => !_downloadedSurahs.contains(number))
        .toList();
    if (remaining.isEmpty) return;
    setState(() {
      _downloadingAudio = true;
      _audioProgress = 0;
      _audioStatus = 'جارٍ تنزيل السور القصيرة...';
    });
    var failed = 0;
    for (var i = 0; i < remaining.length; i++) {
      if (!mounted) return;
      final surah = remaining[i];
      setState(() {
        _audioStatus =
            'جارٍ تنزيل سورة ${toArabicDigits(surah)} من ${toArabicDigits(_essentialSurahs.length)}...';
      });
      try {
        await QuranAudioService.instance.downloadSurah(
          surah,
          onProgress: (progress) {
            if (mounted) {
              setState(
                  () => _audioProgress = (i + progress) / remaining.length);
            }
          },
        );
        _downloadedSurahs.add(surah);
      } catch (_) {
        failed++;
      }
      if (mounted) {
        setState(() => _audioProgress = (i + 1) / remaining.length);
      }
    }
    if (!mounted) return;
    setState(() {
      _downloadingAudio = false;
      _audioStatus = failed == 0
          ? 'اكتمل تنزيل السور القصيرة — جاهزة دون إنترنت'
          : 'تعذّر تنزيل ${toArabicDigits(failed)} ${failed == 1 ? 'سورة' : 'سور'} — يمكنك إعادة المحاولة لاحقاً من مدير الصوت';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppDesign.gold(isDark);
    final heading = AndalusianPalette.heading(isDark);
    final primaryCol =
        isDark ? AndalusianPalette.darkPrimary : AndalusianPalette.lightPrimary;
    final isLastStep = _step == _totalSteps - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('أهلاً بك في ميقات'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: _skip,
            child: Text(isLastStep ? 'تخطٍّ وإنهاء' : 'تخطٍّ'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: List.generate(_totalSteps, (index) {
                        final done = index <= _step;
                        return Expanded(
                          child: Container(
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: done ? gold : AndalusianPalette.border(isDark),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'خطوة ${toArabicDigits(_step + 1)} من ${toArabicDigits(_totalSteps)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AndalusianPalette.textSecondary(isDark),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: _buildStepContent(isDark, gold, heading, primaryCol),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Row(
                children: [
                  if (_step > 0)
                    TextButton.icon(
                      onPressed: () => setState(() => _step--),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: const Text('السابق'),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _goNext,
                    icon: Icon(
                      isLastStep
                          ? Icons.check_circle_outline_rounded
                          : Icons.arrow_back_rounded,
                      size: 20,
                    ),
                    label: Text(
                      isLastStep ? 'ابدأ' : 'التالي',
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryCol,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.innerBorderRadius,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepContent(
    bool isDark,
    Color gold,
    Color heading,
    Color primaryCol,
  ) {
    switch (_step) {
      case 0:
        return _buildWelcomeStep(isDark, gold, heading);
      case 1:
        return _buildCityStep(isDark, gold, heading, primaryCol);
      case 2:
        return _buildMethodStep(isDark, gold, heading, primaryCol);
      case 3:
        return _buildDownloadsStep(isDark, gold, heading, primaryCol);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildWelcomeStep(bool isDark, Color gold, Color heading) {
    return Column(
      children: [
        const SizedBox(height: 16),
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: gold, width: 2),
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/images/miqat.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  Icon(Icons.access_time_filled, size: 48, color: gold),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'تطبيق ميقات',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: heading,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'رفيقك اليومي للقرآن والصلاة — يعمل دون إنترنت',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.7,
            color: AndalusianPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 24),
        _welcomeFeature(
          isDark: isDark,
          icon: Icons.access_time_filled_rounded,
          title: 'مواقيت دقيقة لمدينتك',
          subtitle: 'حساب فلكي دون إنترنت مع أذان في وقته وتنبيهاته',
        ),
        _welcomeFeature(
          isDark: isDark,
          icon: Icons.menu_book_rounded,
          title: 'المصحف كاملاً بخط عثماني',
          subtitle: 'قراءة وتلاوة وتفسير ومتشابهات وحفظ ومراجعة',
        ),
        _welcomeFeature(
          isDark: isDark,
          icon: Icons.mic_rounded,
          title: 'تسميع بالصوت دون إنترنت',
          subtitle: 'سمّع حفظك وصحّح تلاوتك بعد تنزيل الحزمة العربية مرة واحدة',
        ),
        const SizedBox(height: 16),
        Text(
          'خطوات سريعة لتجهيز التطبيق على مدينتك — ويمكنك تخطي أي خطوة',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: AndalusianPalette.textSecondary(isDark),
          ),
        ),
      ],
    );
  }

  Widget _welcomeFeature({
    required bool isDark,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return MiqatCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AndalusianPalette.primaryGreen.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppDesign.gold(isDark), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AndalusianPalette.textPrimary(isDark),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: AndalusianPalette.textSecondary(isDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityStep(
    bool isDark,
    Color gold,
    Color heading,
    Color primaryCol,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'اختر مدينتك',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: heading,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'تُحسب مواقيت الصلاة والأذان على موقع مدينتك دون إنترنت، ويمكنك تغييرها لاحقاً.',
          style: TextStyle(
            fontSize: 13,
            height: 1.7,
            color: AndalusianPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 16),
        ...PrayerCity.cities.map((city) {
          final selected = _selectedCity.id == city.id;
          return MiqatCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => setState(() => _selectedCity = city),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? primaryCol : AndalusianPalette.textSecondary(isDark),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    city.name,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 16,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                      color: AndalusianPalette.textPrimary(isDark),
                    ),
                  ),
                ),
                if (city.id == PrayerCity.defaultCity.id)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'الافتراضية',
                      style: TextStyle(fontSize: 11, color: gold),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMethodStep(
    bool isDark,
    Color gold,
    Color heading,
    Color primaryCol,
  ) {
    final textPrimary = AndalusianPalette.textPrimary(isDark);
    final textSecondary = AndalusianPalette.textSecondary(isDark);
    final modalBg = AndalusianPalette.card(isDark);
    final borderCol = AndalusianPalette.border(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'طريقة حساب المواقيت',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: heading,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'نفس الخيارات الموجودة في ضبط المواقيت داخل التطبيق — ويمكنك تغييرها لاحقاً من شاشة الصلاة.',
          style: TextStyle(
            fontSize: 13,
            height: 1.7,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'طريقة الحساب الفلكية',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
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
              icon: Icon(Icons.keyboard_arrow_down_rounded, color: gold),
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
                      color: _selectedMethod == method ? gold : textPrimary,
                    ),
                  ),
                );
              }).toList(),
              onChanged: (method) {
                if (method != null) {
                  setState(() => _selectedMethod = method);
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'المذهب الفقهي (صلاة العصر)',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _madhabOption(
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
              child: _madhabOption(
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
      ],
    );
  }

  Widget _madhabOption({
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
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 16,
                  color: selected ? primaryCol : textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 13,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                      color: textPrimary,
                    ),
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

  Widget _buildDownloadsStep(
    bool isDark,
    Color gold,
    Color heading,
    Color primaryCol,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'تجهيز الحزم الأساسية',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: heading,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'خطوة اختيارية لمرة واحدة — كل شيء هنا يعمل لاحقاً أيضاً من داخل التطبيق، فلا شيء يمنعك من الدخول إن تخطيت.',
          style: TextStyle(
            fontSize: 13,
            height: 1.7,
            color: AndalusianPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 16),
        _buildPackCard(isDark, gold, primaryCol),
        const SizedBox(height: 12),
        _buildEssentialAudioCard(isDark, gold, primaryCol),
      ],
    );
  }

  Widget _buildPackCard(bool isDark, Color gold, Color primaryCol) {
    final textSecondary = AndalusianPalette.textSecondary(isDark);
    final String statusText;
    final Color statusColor;
    switch (_packStatus) {
      case ArabicPackStatus.installed:
        statusText = 'مثبّتة — التسميع الصوتي يعمل دون إنترنت';
        statusColor = const Color(0xFF2E7D32);
      case ArabicPackStatus.notInstalled:
        statusText = 'غير مثبّتة بعد — نزّلها ليُعمل التسميع دون إنترنت';
        statusColor = const Color(0xFFB7791F);
      case ArabicPackStatus.checking:
        statusText = 'جارٍ فحص الحزمة...';
        statusColor = textSecondary;
      case ArabicPackStatus.unsupported:
        statusText =
            'التعرف الصوتي غير متوفر على هذا الجهاز — سيعمل التسميع أونلاين';
        statusColor = textSecondary;
      case ArabicPackStatus.unknown:
        statusText = 'تعذّر الفحص — يمكنك المتابعة وسيعمل التسميع أونلاين';
        statusColor = textSecondary;
    }

    return MiqatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primaryCol.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.mic_rounded, color: gold, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'حزمة الصوت العربية (للتسميع دون إنترنت)',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_packStatus == ArabicPackStatus.checking)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  _packStatus == ArabicPackStatus.installed
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: statusColor,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(fontSize: 12, height: 1.6, color: statusColor),
                ),
              ),
            ],
          ),
          if (_packStatus == ArabicPackStatus.notInstalled) ...[
            const SizedBox(height: 10),
            ...ArabicSpeechPackService.downloadSteps.map(
              (step) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $step',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _openPackDownload,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text(
                      'تنزيل الحزمة العربية',
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 13),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryCol,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.innerBorderRadius,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _checkPack,
                  child: const Text('أعد الفحص'),
                ),
              ],
            ),
          ],
          if (_packStatus == ArabicPackStatus.unknown)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(
                onPressed: _checkPack,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('فحص الحالة'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEssentialAudioCard(bool isDark, Color gold, Color primaryCol) {
    final textSecondary = AndalusianPalette.textSecondary(isDark);
    final allDownloaded = _downloadedSurahs.length == _essentialSurahs.length;

    return MiqatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primaryCol.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.headphones_rounded, color: gold, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'السور القصيرة للاستماع دون إنترنت',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'السور من الفيل إلى الناس (${toArabicDigits(_essentialSurahs.length)} سور) بصوت مشاري العفاسي — تُنزَّل مرة واحدة وتعمل دون إنترنت. سورة الفاتحة مدمجة في التطبيق وتعمل دون إنترنت دائماً.',
            style: TextStyle(fontSize: 12, height: 1.7, color: textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                allDownloaded
                    ? Icons.check_circle_rounded
                    : Icons.cloud_download_outlined,
                size: 18,
                color: allDownloaded
                    ? const Color(0xFF2E7D32)
                    : textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${toArabicDigits(_downloadedSurahs.length)} من ${toArabicDigits(_essentialSurahs.length)} سور جاهزة دون إنترنت',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ),
            ],
          ),
          if (_downloadingAudio) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _audioProgress,
              backgroundColor: AndalusianPalette.border(isDark),
              color: gold,
            ),
            if (_audioStatus != null) ...[
              const SizedBox(height: 6),
              Text(
                _audioStatus!,
                style: TextStyle(fontSize: 11, color: textSecondary),
              ),
            ],
          ] else if (_audioStatus != null &&
              _downloadedSurahs.length == _essentialSurahs.length) ...[
            const SizedBox(height: 6),
            Text(
              _audioStatus!,
              style:
                  const TextStyle(fontSize: 12, color: Color(0xFF2E7D32)),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: allDownloaded || _downloadingAudio
                  ? null
                  : _downloadEssentialAudio,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                allDownloaded
                    ? 'السور القصيرة جاهزة'
                    : _downloadingAudio
                        ? 'جارٍ التنزيل...'
                        : 'تنزيل السور القصيرة',
                style: const TextStyle(fontFamily: 'Amiri', fontSize: 13),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: primaryCol,
                foregroundColor: Colors.white,
                disabledBackgroundColor: primaryCol.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: AppDesign.innerBorderRadius,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
