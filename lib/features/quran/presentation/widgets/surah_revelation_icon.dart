import 'package:flutter/material.dart';

/// أيقونة نوع نزول السورة مرسومة داخل التطبيق، كما في المصاحف:
///
/// * السور المكية: كعبة سوداء بحزام ذهبي وباب ذهبي.
/// * السور المدنية: القبة الخضراء (قبة المسجد النبوي) بهلال ذهبي.
///
/// الأيقونتان مرسومتان بـ [CustomPainter] ولا تستخدمان أي صورة خارجية،
/// وتتدرجان مع [size] من الأيقونة الكبيرة في القائمة حتى الأيقونة الصغيرة
/// بجانب سطر «مكية/مدنية».
class SurahRevelationIcon extends StatelessWidget {
  const SurahRevelationIcon({
    super.key,
    required this.isMeccan,
    this.size = 34,
  });

  /// صحيح للسور المكية (كعبة)، خطأ للمدنية (قبة خضراء).
  final bool isMeccan;

  /// حجم الأيقونة بالبكسل.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: isMeccan ? const KaabaPainter() : const GreenDomePainter(),
      ),
    );
  }
}

/// الكعبة المشرفة: مكعب أسود بحزام ذهبي في الأعلى وباب ذهبي في الوسط.
/// تُرسم في صندوق 100×100 ثم تُقاس مع حجم الأيقونة.
class KaabaPainter extends CustomPainter {
  const KaabaPainter();

  static const _black = Color(0xFF141414);
  static const _blackTop = Color(0xFF2A2A2A);
  static const _gold = Color(0xFFC9A227);
  static const _goldDark = Color(0xFF8C6D37);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale);

    final body = Paint()..color = _black;
    final top = Paint()..color = _blackTop;
    final gold = Paint()..color = _gold;
    final goldDark = Paint()..color = _goldDark;
    final outline = Paint()
      ..color = _gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // الوجه العلوي (مائل قليلاً ليعطي إحساساً بالمكعب).
    canvas.drawPath(
      Path()
        ..moveTo(20, 30)
        ..lineTo(80, 30)
        ..lineTo(72, 18)
        ..lineTo(28, 18)
        ..close(),
      top,
    );
    // جسم الكعبة.
    canvas.drawRect(const Rect.fromLTWH(20, 30, 60, 58), body);
    // الحزام الذهبي أعلى الجسم.
    canvas.drawRect(const Rect.fromLTWH(20, 34, 60, 8), gold);
    // الباب الذهبي في وسط الجسم.
    canvas.drawRect(const Rect.fromLTWH(44, 58, 12, 30), goldDark);
    canvas.drawRect(
      const Rect.fromLTWH(44, 58, 12, 30),
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // حدّ ذهبي خفيف حول الجسم ليظهر على الخلفيات الداكنة أيضاً.
    canvas.drawRect(const Rect.fromLTWH(20, 30, 60, 58), outline);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// القبة الخضراء: قبة خضراء بهلال ذهبي صغير فوقها وقاعدة حجرية
/// بباب مقوّس، على طراز قبة المسجد النبوي.
/// تُرسم في صندوق 100×100 ثم تُقاس مع حجم الأيقونة.
class GreenDomePainter extends CustomPainter {
  const GreenDomePainter();

  static const _green = Color(0xFF0E8A3E);
  static const _greenDark = Color(0xFF0A6B2E);
  static const _gold = Color(0xFFC9A227);
  static const _stone = Color(0xFFE8E0C8);
  static const _stoneDark = Color(0xFF8C6D37);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale);

    final green = Paint()..color = _green;
    final greenDark = Paint()..color = _greenDark;
    final gold = Paint()..color = _gold;
    final stone = Paint()..color = _stone;
    final stoneOutline = Paint()
      ..color = _stoneDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // القاعدة الحجرية.
    canvas.drawRect(const Rect.fromLTWH(26, 66, 48, 22), stone);
    canvas.drawRect(const Rect.fromLTWH(26, 66, 48, 22), stoneOutline);
    // باب مقوّس في القاعدة.
    canvas.drawPath(
      Path()
        ..moveTo(44, 88)
        ..lineTo(44, 76)
        ..quadraticBezierTo(50, 68, 56, 76)
        ..lineTo(56, 88)
        ..close(),
      greenDark,
    );

    // القبة: قوس يرتفع من القاعدة إلى القمة.
    canvas.drawPath(
      Path()
        ..moveTo(20, 66)
        ..quadraticBezierTo(22, 34, 50, 24)
        ..quadraticBezierTo(78, 34, 80, 66)
        ..close(),
      green,
    );
    // ظل خفيف على يمين القبة يعطي إحساساً بالانحناء.
    canvas.drawPath(
      Path()
        ..moveTo(50, 24)
        ..quadraticBezierTo(78, 34, 80, 66)
        ..lineTo(66, 66)
        ..quadraticBezierTo(64, 40, 50, 26)
        ..close(),
      Paint()..color = _greenDark.withValues(alpha: 0.35),
    );

    // الهلال/القمة الذهبية فوق القبة.
    canvas.drawRect(const Rect.fromLTWH(48.5, 12, 3, 12), gold);
    canvas.drawCircle(const Offset(50, 10), 4, gold);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
