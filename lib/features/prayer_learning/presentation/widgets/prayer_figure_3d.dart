import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../../core/services/app_audio_service.dart';
import '../../data/prayer_learning_data.dart';
import 'prayer_figure.dart';

/// شخصية ثلاثية الأبعاد حقيقية (وليست رسماً مسطحاً) لتعليم الصلاة.
///
/// صراحة المصدر: هذه الشخصية مبنية برمجياً داخل التطبيق كنموذج
/// منخفض التفاصيل (low-poly) بأسلوب نموذج «Muslim Prayer» للفنان
/// Athari.Ayie على Sketchfab (CC-BY 4.0). الملف الأصلي للنموذج
/// غير مدمج لأن تنزيله من Sketchfab يتطلب حساباً ورمز API، ولا
/// يوجد رابط تنزيل مباشر عام. لذلك لا تُعرض هذه الشخصية على أنها
/// ملف Sketchfab الأصلي، بل كبديل مبني داخل التطبيق بنفس الوضعيات.
///
/// كيف يعمل النموذج: كل أجزاء الجسم (رأس، جذع، ذراعان، ساقان)
/// مجسّمات ثلاثية الأبعاد بإحداثيات (x, y, z) حقيقية، تُبنى
/// مفاصلها من زوايا [PrayerPose] نفسها المستخدمة في الدرس، ثم
/// تُسقط على الشاشة بإسقاط منظوري مع كاميرا مدارية يمكن تدويرها
/// وتكبيرها. أي أن تدوير الشخصية يكشف ظهرها وجانبها الآخر فعلاً،
/// وهذا ما يميز النموذج ثلاثي الأبعاد عن الرسم ثنائي الأبعاد.
///
/// التعليق الصوتي: لكل خطوة من الخطوات الـ 15 ملف صوتي عربي
/// مولّد مسبقاً ومضمّن في التطبيق (أوفلاين بالكامل) بصوت رجالي
/// واضح وواثق، ويُشغَّل عند الانتقال للخطوة، مع زر كتم.

// ------------------------------------------------------------------
// رياضيات ثلاثية الأبعاد (بدون اعتماديات خارجية)
// ------------------------------------------------------------------

/// متجه ثلاثي الأبعاد.
class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );
  double get length => math.sqrt(x * x + y * y + z * z);
  Vec3 get normalized {
    final l = length;
    return l < 1e-9 ? const Vec3(0, 1, 0) : this * (1 / l);
  }

  /// تدوير حول المحور Y (العمودي) بزاوية [angle] بالراديان.
  Vec3 rotateY(double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return Vec3(x * c + z * s, y, -x * s + z * c);
  }
}

/// مثلث واحد من مجسّم، بلون مسطح وظل محسوب من اتجاه الضوء.
class Tri3D {
  const Tri3D(this.a, this.b, this.c, this.color);
  final Vec3 a;
  final Vec3 b;
  final Vec3 c;
  final Color color;

  Vec3 get normal => (b - a).cross(c - a).normalized;
  Vec3 get center => Vec3(
        (a.x + b.x + c.x) / 3,
        (a.y + b.y + c.y) / 3,
        (a.z + b.z + c.z) / 3,
      );
}

/// نتيجة بناء الشخصية: المثلثات ومواضع المفاصل لإبرازها.
class PrayerFigure3DModel {
  const PrayerFigure3DModel(this.triangles, this.joints);
  final List<Tri3D> triangles;

  /// مواضع المفاصل (الرأس، اليد، الركبة، القدم، الكتف) في الفضاء.
  final Map<String, Vec3> joints;
}

double _rad(double deg) => deg * math.pi / 180;

/// اتجاه في المستوى الأمامي (x للأمام نحو القبلة، y للأعلى)،
/// بزاوية [angleDeg] مقاسة من الاتجاه المتدلي (للأسفل) نحو الأمام.
Vec3 _sagittalDir(double angleDeg) {
  final a = _rad(angleDeg);
  return Vec3(math.sin(a), -math.cos(a), 0);
}

/// مجسّم صندوقي بين نقطتين [a] و[b] بعرض [width] وعمق [depth].
List<Tri3D> _boxBetween(Vec3 a, Vec3 b, double width, double depth, Color color) {
  final axis = (b - a).normalized;
  final ref = axis.y.abs() > 0.92 ? const Vec3(1, 0, 0) : const Vec3(0, 1, 0);
  final side = axis.cross(ref).normalized * (width / 2);
  final up = side.cross(axis).normalized * (depth / 2);
  final corners = <Vec3>[
    a - side - up,
    a - side + up,
    a + side - up,
    a + side + up,
    b - side - up,
    b - side + up,
    b + side - up,
    b + side + up,
  ];
  return _boxFromCorners(corners, color);
}

/// مجسّم صندوقي محورُه مركزه [center] وأبعاده (sx, sy, sz)،
/// مع تدوير اختياري حول المحور العمودي.
List<Tri3D> _boxAt(Vec3 center, double sx, double sy, double sz, Color color,
    {double yaw = 0}) {
  final hx = sx / 2, hy = sy / 2, hz = sz / 2;
  final corners = <Vec3>[
    for (final dx in <double>[-hx, hx])
      for (final dy in <double>[-hy, hy])
        for (final dz in <double>[-hz, hz])
          center + Vec3(dx, dy, dz).rotateY(yaw),
  ];
  // ترتيب الزوايا كما يتوقعه _boxFromCorners (a: z=-, b: z=+).
  final ordered = <Vec3>[
    corners[0], // -x -y -z
    corners[1], // -x -y +z
    corners[2], // -x +y -z
    corners[3], // -x +y +z
    corners[4], // +x -y -z
    corners[5], // +x -y +z
    corners[6], // +x +y -z
    corners[7], // +x +y +z
  ];
  return _boxFromCorners(ordered, color);
}

List<Tri3D> _boxFromCorners(List<Vec3> c, Color color) {
  // الوجوه الستة للصندوق (كل وجه مثلثان).
  const faces = <List<int>>[
    [0, 1, 3, 2], // a
    [4, 6, 7, 5], // b
    [0, 4, 5, 1], // أسفل/أمام
    [2, 3, 7, 6], // أعلى/خلف
    [0, 2, 6, 4], // جانب
    [1, 5, 7, 3], // جانب
  ];
  final tris = <Tri3D>[];
  for (final f in faces) {
    tris.add(Tri3D(c[f[0]], c[f[1]], c[f[2]], color));
    tris.add(Tri3D(c[f[0]], c[f[2]], c[f[3]], color));
  }
  return tris;
}

/// يبني الشخصية ثلاثية الأبعاد من وضعية [pose].
///
/// الأبعاد بالمتر تقريباً (طول الجسم 1.75م). الألوان: ثوب أبيض
/// مثل نموذج Sketchfab المرجعي، بشرة، طاقية بيضاء، وحزام ذهبي.
PrayerFigure3DModel buildPrayerFigure3D(
  PrayerPose pose, {
  Color robe = const Color(0xFFF5F1E6),
  Color skin = const Color(0xFFE8B98A),
  Color cap = const Color(0xFFFFFFFF),
  Color belt = const Color(0xFFC59B27),
}) {
  const bodyH = 1.75;
  final tris = <Tri3D>[];
  final joints = <String, Vec3>{};

  final hipY = math.max(0.30, pose.hipHeight * bodyH);
  final hip = Vec3(0, hipY, 0);
  final lean = pose.torsoLeanDeg;
  final torsoDir = Vec3(math.sin(_rad(lean)), math.cos(_rad(lean)), 0);
  const torsoLen = 0.55;
  final shoulder = hip + torsoDir * torsoLen;
  final headCenter =
      shoulder + Vec3(math.sin(_rad(lean + pose.headDeg)), math.cos(_rad(lean + pose.headDeg)), 0) * 0.24
      // التفات التسليم يحرّك الرأس جانبياً قليلاً (كما في الرسم السابق).
      + Vec3(pose.headTurn * 0.06, 0, 0);
  joints['head'] = headCenter;
  joints['shoulder'] = shoulder;

  // الجذع + الحزام الذهبي.
  tris.addAll(_boxBetween(hip, shoulder, 0.36, 0.22, robe));
  final beltA = hip + torsoDir * 0.10;
  final beltB = hip + torsoDir * 0.17;
  tris.addAll(_boxBetween(beltA, beltB, 0.37, 0.23, belt));

  // الرأس + الطاقية (مع التفات التسليم حول المحور العمودي).
  final headYaw = pose.headTurn * 0.6;
  tris.addAll(_boxAt(headCenter, 0.20, 0.24, 0.22, skin, yaw: headYaw));
  tris.addAll(_boxAt(
    headCenter + const Vec3(0, 0.13, 0),
    0.22, 0.06, 0.24, cap,
    yaw: headYaw,
  ));

  // الذراعان (يمين ويسار).
  for (final z in <double>[0.14, -0.14]) {
    final shoulderPos = shoulder + Vec3(0, 0, z);
    final elbow = shoulderPos + _sagittalDir(pose.shoulderDeg) * 0.30;
    final hand = elbow + _sagittalDir(pose.shoulderDeg + pose.elbowDeg) * 0.28;
    tris.addAll(_boxBetween(shoulderPos, elbow, 0.11, 0.11, robe));
    tris.addAll(_boxBetween(elbow, hand, 0.10, 0.10, robe));
    tris.addAll(_boxAt(hand, 0.09, 0.12, 0.06, skin));
    if (z > 0) joints['hand'] = hand;
  }

  // الساقان (يمين ويسار)، مع تثبيت الركبة والقدم فوق الأرض.
  for (final z in <double>[0.09, -0.09]) {
    final hipPos = hip + Vec3(0, 0, z);
    final kneeRaw = hipPos + _sagittalDir(pose.thighDeg) * 0.42;
    final knee = Vec3(kneeRaw.x, math.max(0.03, kneeRaw.y), kneeRaw.z);
    final footRaw = knee + _sagittalDir(pose.thighDeg - pose.kneeDeg) * 0.42;
    final foot = Vec3(footRaw.x, math.max(0.03, footRaw.y), footRaw.z);
    tris.addAll(_boxBetween(hipPos, knee, 0.15, 0.15, robe));
    tris.addAll(_boxBetween(knee, foot, 0.13, 0.13, robe));
    tris.addAll(_boxAt(foot + const Vec3(0.06, 0, 0), 0.24, 0.06, 0.10, skin));
    if (z > 0) {
      joints['knee'] = knee;
      joints['foot'] = foot;
    }
  }

  // سجادة الصلاة (مستطيل على الأرض).
  const matColor = Color(0xFF2E7D4F);
  final mat = <Vec3>[
    const Vec3(-0.55, 0.002, -0.50),
    const Vec3(1.05, 0.002, -0.50),
    const Vec3(1.05, 0.002, 0.50),
    const Vec3(-0.55, 0.002, 0.50),
  ];
  tris.add(Tri3D(mat[0], mat[1], mat[2], matColor));
  tris.add(Tri3D(mat[0], mat[2], mat[3], matColor));

  return PrayerFigure3DModel(tris, joints);
}

/// كاميرا مدارية: [yaw] حول المحور العمودي، [pitch] ارتفاع النظر،
/// [distance] بعد الكاميرا، [zoom] تكبير إضافي.
class PrayerCamera3D {
  const PrayerCamera3D({
    this.yaw = 0,
    this.pitch = 0.14,
    this.distance = 3.4,
    this.zoom = 1,
  });
  final double yaw;
  final double pitch;
  final double distance;
  final double zoom;

  PrayerCamera3D copyWith({double? yaw, double? pitch, double? distance, double? zoom}) =>
      PrayerCamera3D(
        yaw: yaw ?? this.yaw,
        pitch: pitch ?? this.pitch,
        distance: distance ?? this.distance,
        zoom: zoom ?? this.zoom,
      );

  /// كاميرا كل منظر من مناظر العرض.
  static PrayerCamera3D forView(PrayerCameraView view) {
    switch (view) {
      case PrayerCameraView.side:
        return const PrayerCamera3D(yaw: 0, pitch: 0.14);
      case PrayerCameraView.front:
        return const PrayerCamera3D(yaw: -math.pi / 2, pitch: 0.14);
      case PrayerCameraView.top:
        return const PrayerCamera3D(yaw: 0, pitch: 1.22, distance: 3.8);
    }
  }

  /// إسقاط منظوري لنقطة ثلاثية الأبعاد على الشاشة.
  /// يعيد (x, y, depth)؛ وكلما كبرت depth كانت النقطة أبعد.
  (double, double, double) project(Vec3 p, Size size) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final x1 = p.x * cy + p.z * sy;
    final z1 = -p.x * sy + p.z * cy;
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final y2 = p.y * cp - z1 * sp;
    final z2 = p.y * sp + z1 * cp;
    final depth = distance - z2;
    final f = math.min(size.width, size.height) * 1.15 * zoom;
    final sx = size.width / 2 + (x1 * f) / depth;
    final sY = size.height * 0.58 - (y2 * f) / depth;
    return (sx, sY, depth);
  }
}

/// رسّام الشخصية ثلاثية الأبعاد: إسقاط منظوري + ترتيب الرسام
/// (الأبعد أولاً) + تظليل مسطح حسب اتجاه الضوء.
class PrayerFigure3DPainter extends CustomPainter {
  PrayerFigure3DPainter({
    required this.pose,
    required this.step,
    required this.camera,
    required this.accentColor,
    this.breath = 0,
  });

  final PrayerPose pose;
  final PrayerStep step;
  final PrayerCamera3D camera;
  final Color accentColor;
  final double breath;

  static const _light = Vec3(0.45, 0.85, 0.55);

  @override
  void paint(Canvas canvas, Size size) {
    final leanPose = PrayerPose(
      hipHeight: pose.hipHeight,
      torsoLeanDeg: pose.torsoLeanDeg + breath,
      headDeg: pose.headDeg,
      shoulderDeg: pose.shoulderDeg,
      elbowDeg: pose.elbowDeg,
      thighDeg: pose.thighDeg,
      kneeDeg: pose.kneeDeg,
      headTurn: pose.headTurn,
    );
    final model = buildPrayerFigure3D(leanPose);

    // فرز المثلثات: الأبعد عن الكاميرا يُرسم أولاً.
    final items = <(double, Tri3D)>[];
    for (final tri in model.triangles) {
      final (_, _, depth) = camera.project(tri.center, size);
      items.add((depth, tri));
    }
    items.sort((a, b) => b.$1.compareTo(a.$1));

    final light = _light.normalized;
    for (final (_, tri) in items) {
      final shade =
          0.62 + 0.38 * (tri.normal.dot(light)).abs().clamp(0.0, 1.0);
      final color = Color.fromARGB(
        255,
        (tri.color.r * shade * 255).round().clamp(0, 255),
        (tri.color.g * shade * 255).round().clamp(0, 255),
        (tri.color.b * shade * 255).round().clamp(0, 255),
      );
      final path = Path();
      for (var i = 0; i < 3; i++) {
        final v = i == 0 ? tri.a : (i == 1 ? tri.b : tri.c);
        final (sx, sy, _) = camera.project(v, size);
        if (i == 0) {
          path.moveTo(sx, sy);
        } else {
          path.lineTo(sx, sy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }

    // إطار السجادة الذهبي.
    final matCorners = <Vec3>[
      const Vec3(-0.55, 0.002, -0.50),
      const Vec3(1.05, 0.002, -0.50),
      const Vec3(1.05, 0.002, 0.50),
      const Vec3(-0.55, 0.002, 0.50),
    ];
    final borderPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 4; i++) {
      final (x1, y1, _) = camera.project(matCorners[i], size);
      final (x2, y2, _) = camera.project(matCorners[(i + 1) % 4], size);
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), borderPaint);
    }

    // إبراز أجزاء الجسم المطلوبة في هذه الخطوة.
    final dotPaint = Paint()..color = accentColor;
    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void dot(Vec3? p) {
      if (p == null) return;
      final (sx, sy, _) = camera.project(p, size);
      canvas.drawCircle(Offset(sx, sy), 7, dotPaint);
      canvas.drawCircle(Offset(sx, sy), 7, ringPaint);
    }

    final highlights = step.highlights;
    if (highlights.any((e) => e.contains('الجبهة') || e.contains('الأذنين'))) {
      dot(model.joints['head']);
    }
    if (highlights.any((e) =>
        e.contains('الكفان') ||
        e.contains('اليمنى') ||
        e.contains('السبابة') ||
        e.contains('اليدان'))) {
      dot(model.joints['hand']);
    }
    if (highlights.any((e) => e.contains('الركبتان') || e.contains('الركبتين'))) {
      dot(model.joints['knee']);
    }
    if (highlights.any((e) => e.contains('القدمين'))) {
      dot(model.joints['foot']);
    }
    if (highlights.any((e) => e.contains('الظهر'))) {
      dot(model.joints['shoulder']);
    }
  }

  @override
  bool shouldRepaint(covariant PrayerFigure3DPainter oldDelegate) {
    return oldDelegate.pose != pose ||
        oldDelegate.step != step ||
        oldDelegate.camera != camera ||
        oldDelegate.breath != breath;
  }
}

/// ملف التعليق الصوتي لكل خطوة (مضمّن في التطبيق، أوفلاين).
String prayerNarrationAsset(String stepId) =>
    'assets/audio/prayer_narration_$stepId.mp3';

/// المسرح التفاعلي ثلاثي الأبعاد: نفس واجهة المسرح السابق
/// (تشغيل تلقائي، سرعة، تمرير، نقاط، تكبير، مناظير) + تدوير
/// الشخصية بالسحب وتعليق صوتي لكل خطوة مع زر كتم.
class PrayerFigure3DStage extends StatefulWidget {
  const PrayerFigure3DStage({
    super.key,
    required this.onStepChanged,
    this.initialStep = 0,
  });

  final ValueChanged<int> onStepChanged;
  final int initialStep;

  @override
  State<PrayerFigure3DStage> createState() => _PrayerFigure3DStageState();
}

class _PrayerFigure3DStageState extends State<PrayerFigure3DStage>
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
  bool _narrationEnabled = true;
  bool _muted = false;
  double _speed = 1;
  PrayerCameraView _view = PrayerCameraView.side;
  PrayerCamera3D _camera = const PrayerCamera3D();
  double _lastScale = 1;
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
    if (AppAudioService.instance.activeContext == 'prayer_learning') {
      unawaited(AppAudioService.instance.stop());
    }
    super.dispose();
  }

  PrayerStep get _step => prayerSteps[_index];

  Future<void> _playNarration() async {
    if (!_narrationEnabled || _muted) return;
    try {
      await AppAudioService.instance.playSource(
        AudioSource.asset(prayerNarrationAsset(_step.id)),
        contextId: 'prayer_learning',
      );
    } catch (e) {
      debugPrint('[PrayerFigure3D] narration failed for ${_step.id}: $e');
    }
  }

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
    unawaited(_playNarration());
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
        unawaited(_playNarration());
        _scheduleAdvance();
        if (_transition.status == AnimationStatus.dismissed) {
          _transition.forward();
        }
      } else {
        _generation++;
      }
    });
  }

  void _setView(PrayerCameraView view) {
    setState(() {
      _view = view;
      _camera = PrayerCamera3D.forView(view);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFD4AF37) : const Color(0xFFC59B27);
    final progress = (_index + _transition.value) / prayerSteps.length;

    return Column(
      children: [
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
            border: Border.all(color: accent.withValues(alpha: 0.4)),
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
                  onScaleStart: (_) => _lastScale = 1,
                  onScaleUpdate: (details) {
                    if (details.pointerCount >= 2) {
                      final factor = details.scale / _lastScale;
                      _lastScale = details.scale;
                      setState(() {
                        _camera = _camera.copyWith(
                          zoom: (_camera.zoom * factor).clamp(0.7, 2.4),
                        );
                      });
                    } else {
                      setState(() {
                        _camera = _camera.copyWith(
                          yaw: _camera.yaw + details.focalPointDelta.dx * 0.008,
                          pitch: (_camera.pitch - details.focalPointDelta.dy * 0.005)
                              .clamp(0.08, 1.30),
                        );
                      });
                    }
                  },
                  child: AnimatedBuilder(
                    animation: Listenable.merge(<Listenable>[_transition, _breath]),
                    builder: (context, _) {
                      final breathValue = math.sin(_breath.value * math.pi) * 1.2;
                      return CustomPaint(
                        painter: PrayerFigure3DPainter(
                          pose: _displayedPose,
                          step: _step,
                          camera: _camera,
                          accentColor: accent,
                          breath: breathValue,
                        ),
                        size: Size.infinite,
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'شخصية 3D',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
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
                      color: i == _index ? accent : accent.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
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
              icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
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
              icon: Icon(Icons.repeat_rounded, color: _loop ? accent : null),
            ),
          ],
        ),
        const SizedBox(height: 8),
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
                onSelected: (_) => _setView(v),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () {
                setState(() => _narrationEnabled = !_narrationEnabled);
                if (!_narrationEnabled &&
                    AppAudioService.instance.activeContext == 'prayer_learning') {
                  unawaited(AppAudioService.instance.stop());
                } else if (_narrationEnabled) {
                  unawaited(_playNarration());
                }
              },
              icon: Icon(_narrationEnabled
                  ? Icons.record_voice_over_rounded
                  : Icons.voice_over_off_rounded),
              label: Text(_narrationEnabled ? 'التعليق الصوتي: يعمل' : 'التعليق الصوتي: متوقف'),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: _muted ? 'إلغاء الكتم' : 'كتم الصوت',
              onPressed: () {
                setState(() => _muted = !_muted);
                if (_muted &&
                    AppAudioService.instance.activeContext == 'prayer_learning') {
                  unawaited(AppAudioService.instance.stop());
                }
              },
              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'إعادة التعليق لهذه الخطوة',
              onPressed: _playNarration,
              icon: const Icon(Icons.replay_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'المس الشكل للانتقال للخطوة التالية • اسحب بإصبع واحد لتدوير الشخصية • قرّب بإصبعين للتكبير',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
