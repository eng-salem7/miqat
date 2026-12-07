import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import '../../data/qibla_service.dart';

/// شاشة بوصلة القبلة.
///
/// تعرض اتجاه القبلة من موقع المستخدم باستخدام حساس اتجاه الجهاز،
/// مع إبرة/سهم واضح ودرجة الاتجاه بالأرقام المشرقية. تعمل أوفلاين
/// بعد تحديد الموقع مرة واحدة: يُحفظ الموقع واتجاه القبلة المحسوب
/// محلياً، ولا تحتاج إنترنت عند كل فتح.
class QiblaCompassScreen extends StatefulWidget {
  const QiblaCompassScreen({super.key});

  @override
  State<QiblaCompassScreen> createState() => _QiblaCompassScreenState();
}

class _QiblaCompassScreenState extends State<QiblaCompassScreen> {
  final QiblaService _qiblaService = QiblaService.instance;

  StreamSubscription<CompassEvent?>? _compassSubscription;
  QiblaLocation? _location;
  QiblaLocationStatus? _locationStatus;
  bool _loadingLocation = true;
  bool _requestingLocation = false;

  double? _heading;
  bool _compassChecked = false;

  @override
  void initState() {
    super.initState();
    _compassSubscription = FlutterCompass.events?.listen((event) {
      if (!mounted) return;
      setState(() {
        _heading = event.heading;
        _compassChecked = true;
      });
    });
    _loadLocation(autoRequest: true);
  }

  @override
  void dispose() {
    _compassSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadLocation({required bool autoRequest}) async {
    final saved = await _qiblaService.getSavedLocation();
    if (!mounted) return;
    setState(() {
      _location = saved;
      _loadingLocation = false;
    });
    // بلا موقع محفوظ: حاول تحديد الموقع مرة واحدة بهدوء.
    if (autoRequest && saved.isDefault) {
      await _requestLocation();
    }
  }

  Future<void> _requestLocation() async {
    if (_requestingLocation) return;
    setState(() => _requestingLocation = true);
    final (status, location) = await _qiblaService.requestAndSaveLocation();
    if (!mounted) return;
    setState(() {
      _requestingLocation = false;
      _locationStatus = status;
      if (location != null) _location = location;
    });
  }

  /// الفرق الزاوي بين اتجاه الجهاز واتجاه القبلة (0-180).
  double? get _angleDifference {
    final heading = _heading;
    final bearing = _location?.bearing;
    if (heading == null || bearing == null) return null;
    var diff = (heading - bearing).abs() % 360;
    if (diff > 180) diff = 360 - diff;
    return diff;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldCol = isDark
        ? AndalusianPalette.darkAccentGold
        : AndalusianPalette.lightAccentGold;
    final location = _location;
    final bearing = location?.bearing;
    final aligned = _angleDifference != null && _angleDifference! <= 5;

    return Scaffold(
      appBar: AppBar(
        title: const Text('بوصلة القبلة'),
        actions: const [ThemeToggleButton()],
      ),
      body: _loadingLocation
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // حالة المحاذاة
                  if (_heading != null && bearing != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: aligned
                            ? const Color(0xFF2E7D32).withValues(alpha: 0.12)
                            : goldCol.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: aligned
                              ? const Color(0xFF2E7D32)
                              : goldCol.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            aligned
                                ? Icons.check_circle_rounded
                                : Icons.explore_rounded,
                            color: aligned
                                ? const Color(0xFF2E7D32)
                                : goldCol,
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              aligned
                                  ? 'أنت متجه نحو القبلة الآن — تقبّل الله'
                                  : 'أدر هاتفك ببطء حتى يطابق المؤشر الذهبي السهم في الأعلى',
                              style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_compassChecked && _heading == null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: Colors.orange.withValues(alpha: 0.5)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.sensors_off_rounded,
                              color: Colors.orange, size: 26),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'جهازك لا يدعم حساس البوصلة، فيظهر اتجاه القبلة بالأرقام فقط',
                              style: TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 20),

                  // سهم ثابت يشير للأعلى (اتجاه القبلة عند المحاذاة)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: goldCol.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(color: goldCol, width: 1.5),
                      ),
                      child: Icon(Icons.arrow_upward_rounded,
                          color: goldCol, size: 30),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // قرص البوصلة الدوّار
                  Center(
                    child: SizedBox(
                      width: 280,
                      height: 280,
                      child: _heading == null
                          ? _QiblaDial(
                              bearing: bearing ?? 0,
                              goldColor: goldCol,
                            )
                          : Transform.rotate(
                              angle: -_heading! * math.pi / 180,
                              child: _QiblaDial(
                                bearing: bearing ?? 0,
                                goldColor: goldCol,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // الأرقام: اتجاه القبلة واتجاه الجهاز والمسافة
                  if (bearing != null)
                    Row(
                      children: [
                        Expanded(
                          child: _buildNumberCard(
                            label: 'اتجاه القبلة',
                            value:
                                '${convertWesternDigits(bearing.toStringAsFixed(0))}°',
                            icon: Icons.explore_rounded,
                            color: goldCol,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildNumberCard(
                            label: 'اتجاهك الآن',
                            value: _heading == null
                                ? '—'
                                : '${convertWesternDigits(_heading!.toStringAsFixed(0))}°',
                            icon: Icons.navigation_rounded,
                            color: isDark
                                ? AndalusianPalette.darkTextPrimary
                                : AndalusianPalette.lightTextPrimary,
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 12),

                  if (location != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AndalusianPalette.darkSurface
                            : AndalusianPalette.lightSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: isDark
                                ? AndalusianPalette.darkBorder
                                : AndalusianPalette.lightBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(Icons.location_on_rounded,
                                  color: goldCol, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  location.isDefault
                                      ? 'الموقع الافتراضي: العاصمة صنعاء (مواقيت الصلاة نفسها)'
                                      : 'موقعك المحفوظ على جهازك — يعمل دون إنترنت',
                                  style: const TextStyle(
                                      fontSize: 13, height: 1.6),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.mosque_rounded,
                                  color: goldCol, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'المسافة إلى الكعبة المشرفة: ${convertWesternDigits(QiblaService.distanceToKaabaKm(location.latitude, location.longitude).toStringAsFixed(0))} كم تقريباً',
                                  style: const TextStyle(
                                      fontSize: 13, height: 1.6),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 16),

                  // حالة إذن الموقع
                  if (_locationStatus == QiblaLocationStatus.denied ||
                      _locationStatus ==
                          QiblaLocationStatus.deniedForever ||
                      _locationStatus ==
                          QiblaLocationStatus.serviceDisabled ||
                      _locationStatus == QiblaLocationStatus.failed)
                    _buildPermissionCard(goldCol),

                  const SizedBox(height: 12),

                  // تحديث الموقع
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      side: BorderSide(color: goldCol, width: 1.2),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _requestingLocation
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.my_location_rounded, color: goldCol),
                    label: Text(
                      _requestingLocation
                          ? 'جارٍ تحديد موقعك...'
                          : 'تحديث موقعي',
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed:
                        _requestingLocation ? null : _requestLocation,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'يُحفظ موقعك على جهازك فقط، ولا يُرسل لأي خادم، وتعمل البوصلة دون إنترنت بعد تحديده مرة واحدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.6),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  Widget _buildPermissionCard(Color goldCol) {
    final status = _locationStatus;
    final isForever = status == QiblaLocationStatus.deniedForever;
    final message = switch (status) {
      QiblaLocationStatus.denied =>
        'لم تمنح ميقات إذن الموقع بعد، فيُحسب اتجاه القبلة من صنعاء افتراضياً. امنح الإذن ليُحسب من موقعك الحقيقي.',
      QiblaLocationStatus.deniedForever =>
        'رُفض إذن الموقع نهائياً من إعدادات الجهاز. افتح إعدادات التطبيق وفعّل إذن الموقع ليُحسب اتجاه القبلة من موقعك.',
      QiblaLocationStatus.serviceDisabled =>
        'خدمة الموقع (GPS) مغلقة في جهازك. فعّلها من الإعدادات ثم حدّث موقعك.',
      _ =>
        'تعذّر تحديد موقعك الآن. تأكد من تشغيل خدمة الموقع وحاول مجدداً.',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: goldCol.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: goldCol.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.location_off_rounded, color: goldCol, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'إذن الموقع',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(message, style: const TextStyle(fontSize: 13, height: 1.7)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: goldCol,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: isForever
                      ? () => _qiblaService.openAppSettings()
                      : _requestLocation,
                  child: Text(isForever ? 'فتح الإعدادات' : 'طلب الإذن'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNumberCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

/// قرص البوصلة: دائرة بتدرجات كل ١٥ درجة، والاتجاهات الأربعة،
/// وعلامة ذهبية «القبلة» عند زاوية الاتجاه.
class _QiblaDial extends StatelessWidget {
  const _QiblaDial({required this.bearing, required this.goldColor});

  final double bearing;
  final Color goldColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _QiblaDialPainter(bearing: bearing, goldColor: goldColor),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: goldColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: goldColor, width: 1.2),
          ),
          child: Icon(Icons.mosque_rounded, color: goldColor, size: 34),
        ),
      ),
    );
  }
}

class _QiblaDialPainter extends CustomPainter {
  _QiblaDialPainter({required this.bearing, required this.goldColor});

  final double bearing;
  final Color goldColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // الخلفية
    final bgPaint = Paint()
      ..color = goldColor.withValues(alpha: 0.05)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    final borderPaint = Paint()
      ..color = goldColor.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, borderPaint);
    canvas.drawCircle(center, radius - 26, borderPaint);

    // التدرجات
    for (var deg = 0; deg < 360; deg += 15) {
      final isCardinal = deg % 90 == 0;
      final rad = deg * math.pi / 180;
      final inner = radius - (isCardinal ? 18 : 10);
      final p1 = Offset(
        center.dx + inner * math.sin(rad),
        center.dy - inner * math.cos(rad),
      );
      final p2 = Offset(
        center.dx + (radius - 4) * math.sin(rad),
        center.dy - (radius - 4) * math.cos(rad),
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = isCardinal ? goldColor : goldColor.withValues(alpha: 0.5)
          ..strokeWidth = isCardinal ? 2.5 : 1.2,
      );
    }

    // الاتجاهات الأربعة
    const cardinals = ['ش', 'ق', 'ج', 'غ'];
    for (var i = 0; i < 4; i++) {
      final rad = i * 90 * math.pi / 180;
      final pos = Offset(
        center.dx + (radius - 44) * math.sin(rad),
        center.dy - (radius - 44) * math.cos(rad),
      );
      final textPainter = TextPainter(
        text: TextSpan(
          text: cardinals[i],
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: i == 0 ? goldColor : Colors.grey,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      textPainter.paint(
        canvas,
        pos - Offset(textPainter.width / 2, textPainter.height / 2),
      );
    }

    // علامة القبلة الذهبية عند زاوية الاتجاه، ونصها داخل الحلقة
    final qRad = bearing * math.pi / 180;
    final qPos = Offset(
      center.dx + (radius - 26) * math.sin(qRad),
      center.dy - (radius - 26) * math.cos(qRad),
    );
    final markerPaint = Paint()
      ..color = goldColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(qPos, 9, markerPaint);
    final qLabel = TextPainter(
      text: TextSpan(
        text: 'القبلة',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: goldColor,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final labelPos = Offset(
      center.dx + (radius - 58) * math.sin(qRad),
      center.dy - (radius - 58) * math.cos(qRad),
    );
    qLabel.paint(
      canvas,
      labelPos - Offset(qLabel.width / 2, qLabel.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _QiblaDialPainter oldDelegate) =>
      oldDelegate.bearing != bearing || oldDelegate.goldColor != goldColor;
}
