import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/prayer_learning_data.dart';

/// زوايا العرض (كاميرا) للشكل المتحرك.
enum PrayerCameraView { side, front, top }

extension PrayerCameraViewLabel on PrayerCameraView {
  String get label {
    switch (this) {
      case PrayerCameraView.side:
        return 'جانبية';
      case PrayerCameraView.front:
        return 'أمامية';
      case PrayerCameraView.top:
        return 'علوية';
    }
  }
}

/// رسّام الشكل المتحرك: مصلٍّ بثوب أخضر وطاقية، منظر جانبي
/// مفصلي (رأس، جذع، ذراعان، ساقان) تتحرك مفاصله بين الوضعيات.
/// المنظر الأمامي يرسم الشكل من الأمام بشكل مبسط، والمنظر العلوي
/// يرسم سجادة الصلاة مع مواضع الأعضاء السبعة في السجود.
class PrayerFigurePainter extends CustomPainter {
  PrayerFigurePainter({
    required this.pose,
    required this.step,
    required this.view,
    required this.robeColor,
    required this.accentColor,
    required this.skinColor,
    this.breath = 0,
  });

  final PrayerPose pose;
  final PrayerStep step;
  final PrayerCameraView view;
  final Color robeColor;
  final Color accentColor;
  final Color skinColor;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    switch (view) {
      case PrayerCameraView.side:
        _paintSide(canvas, size);
        break;
      case PrayerCameraView.front:
        _paintFront(canvas, size);
        break;
      case PrayerCameraView.top:
        _paintTop(canvas, size);
        break;
    }
  }

  double _rad(double deg) => deg * math.pi / 180;

  Offset _dir(double angleDeg, double length) {
    final a = _rad(angleDeg);
    return Offset(math.sin(a) * length, math.cos(a) * length);
  }

  void _paintSide(Canvas canvas, Size size) {
    final groundY = size.height * 0.86;
    final h = size.height * 0.72;
    final cx = size.width * 0.42;
    final lean = pose.torsoLeanDeg + breath;

    // سجادة الصلاة
    final matPaint = Paint()..color = accentColor.withValues(alpha: 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.08, groundY - 4, size.width * 0.84, 16),
        const Radius.circular(8),
      ),
      matPaint,
    );

    // ظل الجسم (يتسع كلما انخفض الجسم)
    final shadowPaint = Paint()..color = Colors.black.withValues(alpha: 0.18);
    final shadowW = size.width * (0.16 + pose.hipHeight * 0.18);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + 0.05 * size.width, groundY + 8),
        width: shadowW,
        height: 10,
      ),
      shadowPaint,
    );

    final hip = Offset(cx, groundY - pose.hipHeight * h);
    final torsoLen = 0.34 * h;
    final torsoDir = _dir(lean, torsoLen);
    final shoulder = hip + torsoDir;
    final headCenter = shoulder + _dir(lean + pose.headDeg, 0.10 * h);

    // الساقان
    final legPaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.045
      ..strokeCap = StrokeCap.round;
    final thighDir = _dir(pose.thighDeg, 0.24 * h);
    final knee = hip + thighDir;
    final shinDir = _dir(pose.thighDeg - pose.kneeDeg, 0.24 * h);
    final foot = knee + shinDir;
    canvas.drawLine(hip, knee, legPaint);
    canvas.drawLine(knee, foot, legPaint);
    // القدم
    canvas.drawLine(
      foot,
      foot + const Offset(14, 2),
      Paint()
        ..color = skinColor
        ..strokeWidth = h * 0.03
        ..strokeCap = StrokeCap.round,
    );

    // الذراعان
    final armPaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.034
      ..strokeCap = StrokeCap.round;
    final upperDir = _dir(pose.shoulderDeg, 0.22 * h);
    final elbow = shoulder + upperDir;
    final foreDir = _dir(pose.shoulderDeg + pose.elbowDeg, 0.20 * h);
    final hand = elbow + foreDir;
    canvas.drawLine(shoulder, elbow, armPaint);
    canvas.drawLine(elbow, hand, armPaint);
    canvas.drawCircle(hand, h * 0.028, Paint()..color = skinColor);

    // الجذع
    final torsoPaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.085
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(hip, shoulder, torsoPaint);
    // حزام ذهبي عند الوسط
    canvas.drawCircle(
      hip + torsoDir * 0.25,
      h * 0.045,
      Paint()..color = accentColor.withValues(alpha: 0.55),
    );

    // الرأس (مع التفات التسليم)
    final headX = headCenter.dx + pose.headTurn * size.width * 0.05;
    canvas.drawCircle(
      Offset(headX, headCenter.dy),
      h * 0.058,
      Paint()..color = skinColor,
    );
    // الطاقية
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(headX, headCenter.dy),
        radius: h * 0.058,
      ),
      math.pi,
      math.pi,
      true,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );

    _paintHighlights(canvas, size, headCenter, hand, knee, foot, shoulder);
  }

  void _paintHighlights(
    Canvas canvas,
    Size size,
    Offset head,
    Offset hand,
    Offset knee,
    Offset foot,
    Offset shoulder,
  ) {
    final highlights = step.highlights;
    if (highlights.isEmpty) return;
    final dotPaint = Paint()..color = accentColor;
    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void dot(Offset p) {
      canvas.drawCircle(p, 7, dotPaint);
      canvas.drawCircle(p, 7, ringPaint);
    }

    if (highlights.any((e) => e.contains('الجبهة') || e.contains('الأذنين'))) {
      dot(head);
    }
    if (highlights.any(
      (e) =>
          e.contains('الكفان') ||
          e.contains('اليمنى') ||
          e.contains('السبابة') ||
          e.contains('اليدان'),
    )) {
      dot(hand);
    }
    if (highlights.any((e) => e.contains('الركبتان') || e.contains('الركبتين'))) {
      dot(knee);
    }
    if (highlights.any((e) => e.contains('القدمين'))) {
      dot(foot);
    }
    if (highlights.any((e) => e.contains('الظهر'))) {
      dot(shoulder);
    }
  }

  void _paintFront(Canvas canvas, Size size) {
    final groundY = size.height * 0.86;
    final h = size.height * 0.72;
    final cx = size.width * 0.5;
    final hip = Offset(cx, groundY - pose.hipHeight * h);
    final shoulder = Offset(cx, hip.dy - 0.34 * h);
    final headCenter = Offset(cx, shoulder.dy - 0.10 * h);

    final matPaint = Paint()..color = accentColor.withValues(alpha: 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.2, groundY - 4, size.width * 0.6, 16),
        const Radius.circular(8),
      ),
      matPaint,
    );

    final robePaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.085
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(hip, shoulder, robePaint);

    // الساقان
    final legPaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.04
      ..strokeCap = StrokeCap.round;
    final spread = pose.thighDeg > 40 ? 0.10 * h : 0.05 * h;
    canvas.drawLine(hip + Offset(-spread, 0), Offset(hip.dx - spread, groundY), legPaint);
    canvas.drawLine(hip + Offset(spread, 0), Offset(hip.dx + spread, groundY), legPaint);

    // الذراعان: مرفوعتان في التكبير، مطويتان على الصدر، أو متدليتان
    final armPaint = Paint()
      ..color = robeColor
      ..strokeWidth = h * 0.032
      ..strokeCap = StrokeCap.round;
    if (pose.shoulderDeg > 120) {
      canvas.drawLine(shoulder + const Offset(-6, 0),
          shoulder + Offset(-0.14 * h, -0.22 * h), armPaint);
      canvas.drawLine(shoulder + const Offset(6, 0),
          shoulder + Offset(0.14 * h, -0.22 * h), armPaint);
    } else if (pose.elbowDeg > 50) {
      canvas.drawLine(shoulder + const Offset(-8, 0), Offset(cx, shoulder.dy + 0.12 * h), armPaint);
      canvas.drawLine(shoulder + const Offset(8, 0), Offset(cx, shoulder.dy + 0.12 * h), armPaint);
    } else {
      canvas.drawLine(shoulder + const Offset(-8, 0),
          Offset(cx - 0.09 * h, hip.dy - 0.05 * h), armPaint);
      canvas.drawLine(shoulder + const Offset(8, 0),
          Offset(cx + 0.09 * h, hip.dy - 0.05 * h), armPaint);
    }

    canvas.drawCircle(headCenter, h * 0.058, Paint()..color = skinColor);
    canvas.drawArc(
      Rect.fromCircle(center: headCenter, radius: h * 0.058),
      math.pi,
      math.pi,
      true,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  void _paintTop(Canvas canvas, Size size) {
    // منظر علوي للسجادة مع مواضع الأعضاء السبعة في السجود.
    final matRect = Rect.fromLTWH(
      size.width * 0.18,
      size.height * 0.08,
      size.width * 0.64,
      size.height * 0.84,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(matRect, const Radius.circular(14)),
      Paint()..color = accentColor.withValues(alpha: 0.20),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(matRect, const Radius.circular(14)),
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // سهم القبلة
    final arrowPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final ax = size.width * 0.5;
    canvas.drawLine(Offset(ax, size.height * 0.20), Offset(ax, size.height * 0.12), arrowPaint);
    canvas.drawLine(Offset(ax, size.height * 0.12), Offset(ax - 8, size.height * 0.16), arrowPaint);
    canvas.drawLine(Offset(ax, size.height * 0.12), Offset(ax + 8, size.height * 0.16), arrowPaint);

    final dotPaint = Paint()..color = accentColor;
    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void dot(double fx, double fy) {
      final p = Offset(size.width * fx, size.height * fy);
      canvas.drawCircle(p, 9, dotPaint);
      canvas.drawCircle(p, 9, ringPaint);
    }

    dot(0.50, 0.30); // الجبهة والأنف
    dot(0.32, 0.46); // الكف اليمنى
    dot(0.68, 0.46); // الكف اليسرى
    dot(0.38, 0.64); // الركبة اليمنى
    dot(0.62, 0.64); // الركبة اليسرى
    dot(0.42, 0.82); // أطراف القدم اليمنى
    dot(0.58, 0.82); // أطراف القدم اليسرى
  }

  @override
  bool shouldRepaint(covariant PrayerFigurePainter oldDelegate) {
    return oldDelegate.pose != pose ||
        oldDelegate.step != step ||
        oldDelegate.view != view ||
        oldDelegate.breath != breath;
  }
}

/// المسرح التفاعلي للشكل المتحرك: تشغيل تلقائي، إيقاف مؤقت، سرعة،
/// تمرير بالسحب، نقاط للتنقل المباشر، تكبير بالقرص، ومناظير مختلفة.
class PrayerFigureStage extends StatefulWidget {
  const PrayerFigureStage({
    super.key,
    required this.onStepChanged,
    this.initialStep = 0,
  });

  final ValueChanged<int> onStepChanged;

  /// الخطوة التي يبدأ منها العرض (للقفز من قائمة الأركان).
  final int initialStep;

  @override
  State<PrayerFigureStage> createState() => _PrayerFigureStageState();
}

class _PrayerFigureStageState extends State<PrayerFigureStage>
    with TickerProviderStateMixin {
  static const List<double> speeds = <double>[0.5, 1, 1.5, 2];

  late final AnimationController _transition;
  late final AnimationController _breath;
  late PrayerPose _fromPose;
  late PrayerPose _toPose;
  late int _index;
  bool _playing = false;
  bool _loop = false;
  bool _completed = false;
  double _speed = 1;
  PrayerCameraView _view = PrayerCameraView.side;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.initialStep.clamp(0, prayerSteps.length - 1);
    _fromPose = prayerSteps[_index].pose;
    _toPose = prayerSteps[_index].pose;
    _transition = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _scheduleAdvance();
        }
      });
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _generation++;
    _transition.dispose();
    _breath.dispose();
    super.dispose();
  }

  PrayerStep get _step => prayerSteps[_index];

  void _scheduleAdvance() {
    if (!_playing) return;
    final gen = ++_generation;
    final dwell = Duration(
      milliseconds: (_step.holdSeconds * 1000 / _speed).round(),
    );
    Future.delayed(dwell, () {
      if (!mounted || gen != _generation || !_playing) return;
      if (_index >= prayerSteps.length - 1) {
        if (_loop) {
          _goTo(0);
        } else {
          setState(() {
            _playing = false;
            _completed = true;
          });
        }
        return;
      }
      _goTo(_index + 1);
    });
  }

  void _goTo(int index) {
    final target = index.clamp(0, prayerSteps.length - 1);
    _generation++;
    setState(() {
      _fromPose = _displayedPose;
      _toPose = prayerSteps[target].pose;
      _index = target;
      _completed = false;
    });
    widget.onStepChanged(target);
    _transition
      ..duration = Duration(milliseconds: (900 / _speed).round())
      ..reset()
      ..forward();
  }

  PrayerPose get _displayedPose {
    final t = Curves.easeInOut.transform(_transition.value);
    return PrayerPose.lerp(_fromPose, _toPose, t);
  }

  void _togglePlay() {
    setState(() {
      _playing = !_playing;
      if (_playing) {
        if (_completed || _index >= prayerSteps.length - 1) {
          _completed = false;
          _goTo(0);
          return;
        }
        _scheduleAdvance();
        if (_transition.status == AnimationStatus.dismissed) {
          _transition.forward();
        }
      } else {
        _generation++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final robe = isDark ? const Color(0xFF1B6B4A) : const Color(0xFF0B3D2E);
    final accent = isDark ? const Color(0xFFD4AF37) : const Color(0xFFC59B27);
    final skin = const Color(0xFFE8B98A);
    final progress =
        (_index + _transition.value) / prayerSteps.length;

    return Column(
      children: [
        // المسرح
        Container(
          height: 300,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: isDark
                  ? <Color>[const Color(0xFF0D2B1E), const Color(0xFF061A12)]
                  : <Color>[const Color(0xFFFBF9F4), const Color(0xFFEFECE0)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(
              color: accent.withValues(alpha: 0.4),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () {
                    if (_index < prayerSteps.length - 1) {
                      _goTo(_index + 1);
                    } else {
                      _goTo(0);
                    }
                  },
                  onHorizontalDragEnd: (details) {
                    final v = details.primaryVelocity ?? 0;
                    if (v < -200 && _index < prayerSteps.length - 1) {
                      _goTo(_index + 1);
                    } else if (v > 200 && _index > 0) {
                      _goTo(_index - 1);
                    }
                  },
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 3,
                    child: AnimatedBuilder(
                      animation: Listenable.merge(<Listenable>[
                        _transition,
                        _breath,
                      ]),
                      builder: (context, _) {
                        final breathValue =
                            math.sin(_breath.value * math.pi) * 1.2;
                        return CustomPaint(
                          painter: PrayerFigurePainter(
                            pose: _displayedPose,
                            step: _step,
                            view: _view,
                            robeColor: robe,
                            accentColor: accent,
                            skinColor: skin,
                            breath: breathValue,
                          ),
                          size: Size.infinite,
                        );
                      },
                    ),
                  ),
                ),
              ),
              // شارة الخطوة
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'الخطوة ${_index + 1} من ${prayerSteps.length} • ${_step.group} • الركعة ${_step.rakah}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              // شارة المنظر العلوي
              if (_view == PrayerCameraView.top)
                const Positioned(
                  bottom: 10,
                  left: 10,
                  right: 10,
                  child: Text(
                    'الأعضاء السبعة في السجود: الجبهة والأنف، الكفان، الركبتان، أطراف القدمين',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              if (_completed)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.55),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.white,
                          size: 48,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'أحسنت! أكملت الدرس كاملاً',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _goTo(0),
                          icon: const Icon(Icons.replay_rounded),
                          label: const Text('إعادة الدرس'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // شريط التقدم (قابل للسحب)
        Row(
          children: [
            const Icon(Icons.play_arrow_rounded, size: 18),
            Expanded(
              child: Slider(
                value: progress.clamp(0.0, 1.0),
                onChanged: (value) {
                  final target = (value * prayerSteps.length)
                      .floor()
                      .clamp(0, prayerSteps.length - 1);
                  _goTo(target);
                },
              ),
            ),
            Text(
              '${((_index + 1) / prayerSteps.length * 100).round()}٪',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        // نقاط الخطوات
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < prayerSteps.length; i++)
                GestureDetector(
                  onTap: () => _goTo(i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 26 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? accent
                          : accent.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // أزرار التحكم
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              tooltip: 'الخطوة السابقة',
              onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _togglePlay,
              icon: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(_playing ? 'إيقاف مؤقت' : 'تشغيل تلقائي'),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'الخطوة التالية',
              onPressed: _index < prayerSteps.length - 1
                  ? () => _goTo(_index + 1)
                  : null,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: _loop ? 'إيقاف التكرار' : 'تكرار تلقائي',
              onPressed: () => setState(() => _loop = !_loop),
              icon: Icon(
                Icons.repeat_rounded,
                color: _loop ? accent : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // السرعة والمنظر
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            const Text('السرعة:', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final s in speeds)
              ChoiceChip(
                label: Text('$s×'),
                selected: _speed == s,
                onSelected: (_) => setState(() => _speed = s),
              ),
            const SizedBox(width: 8),
            const Text('المنظر:', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final v in PrayerCameraView.values)
              ChoiceChip(
                label: Text(v.label),
                selected: _view == v,
                onSelected: (_) => setState(() => _view = v),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'المس الشكل للانتقال للخطوة التالية • اسحب يميناً أو يساراً للتنقل • قرّب بإصبعين للتكبير',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
