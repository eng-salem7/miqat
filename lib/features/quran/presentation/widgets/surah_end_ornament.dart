import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';

/// هل هذه الآية هي آخر آية في سورتها؟
bool isLastAyahOfSurah(Surah surah, Ayah ayah) =>
    ayah.numberInSurah == surah.ayahs.length;

/// زخرفة نهاية السورة على طراز المصحف، كما في صفحة المصحف المرجعية
/// (نهاية سورة الصافات): إطار ذهبي مزدوج يحمل اسم السورة في الوسط
/// بخط المصحف العثماني، ونوع نزولها (مكية/مدنية) في طرف،
/// وعدد آياتها بالأرقام المشرقية في الطرف الآخر.
///
/// تظهر بعد آخر آية في السورة داخل صفحة المصحف، ولا تغيّر أي وظيفة.
class SurahEndOrnament extends StatelessWidget {
  const SurahEndOrnament({super.key, required this.surah});

  final Surah surah;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMeccan = surah.revelationType == 'Meccan';
    final revelationLabel = isMeccan ? 'مكية' : 'مدنية';

    final bg = isDark ? AndalusianPalette.darkModal : const Color(0xFFF7F2E4);
    final gold = isDark
        ? AndalusianPalette.darkPrimary
        : const Color(0xFFC5A059);
    final goldSoft = isDark
        ? AndalusianPalette.darkBorder
        : const Color(0xFFC5A059).withAlpha(140);
    final nameColor = isDark
        ? AndalusianPalette.darkAccentGold
        : const Color(0xFF156575);
    final labelColor = isDark
        ? AndalusianPalette.darkTextSecondary
        : const Color(0xFF8C6D37);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: gold, width: 1.6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: goldSoft, width: 1),
        ),
        child: Row(
          children: [
            _sideMedallion(revelationLabel, labelColor, goldSoft),
            Expanded(
              child: Text(
                surah.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Uthmani',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: nameColor,
                ),
              ),
            ),
            _sideMedallion(
              'آياتها ${toArabicDigits(surah.ayahs.length)}',
              labelColor,
              goldSoft,
            ),
          ],
        ),
      ),
    );
  }

  /// وسام جانبي صغير (مكية/مدنية أو آياتها N) داخل إطار ذهبي خفيف.
  Widget _sideMedallion(String text, Color color, Color borderColor) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Amiri',
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
