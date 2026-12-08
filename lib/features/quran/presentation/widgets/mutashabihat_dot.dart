import 'package:flutter/material.dart';

import '../../data/mutashabihat_service.dart';
import '../../domain/quran_models.dart';

/// نقطة زرقاء صغيرة تُعرض قبل نص الآية التي لها متشابهات قوية، في
/// صفحة المصحف، ليعرف القارئ أن لهذه الآية متشابهات قبل أن
/// يضغط عليها.
///
/// «تشابه قوي» = مشاركة عبارة متتالية من ٦ كلمات فأكثر مع آية
/// أخرى ([MutashabihatService.strongMinPhraseWords]). قيس على
/// البيانات الفعلية: 1131 من 6236 آية (18.1%)، مقابل 68% لأي
/// عبارة ثلاثية مشتركة — فالنقاط أقل بكثير وأوضح دلالة.
///
/// النقطة للعرض فقط — لا تغيّر وظيفة الضغط على الآية ولا ورقة
/// المتشابهات ولا التسميع. والبسملة لا نقطة لها أبداً لأنها
/// تُعرض كترويسة غير مرقّمة وليست آية.
class MutashabihatDot extends StatelessWidget {
  const MutashabihatDot({super.key, this.size = 6});

  /// قطر الدائرة بالبكسل المنطقي (6 افتراضياً).
  final double size;

  /// أزرق واضح في الوضعين الفاتح والداكن، ومختلف عن الذهبي
  /// المستخدم لعلامات نهاية الآيات.
  static const Color dotColor = Color(0xFF1E88E5);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'لها متشابهات قوية',
      child: Container(
        width: size,
        height: size,
        // في RTL تكون «النهاية» هي اليسار، أي الجهة التي يبدأ
        // منها نص الآية بعد النقطة.
        margin: const EdgeInsetsDirectional.only(end: 2),
        decoration: const BoxDecoration(
          color: dotColor,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// span النقطة الزرقاء قبل نص آية لها متشابهات، للاستخدام داخل
/// نص صفحة المصحف (Text.rich).
const WidgetSpan mutashabihatDotSpan = WidgetSpan(
  alignment: PlaceholderAlignment.middle,
  child: MutashabihatDot(),
);

/// أرقام الآيات العامة (1..6236) في [ayahs] التي لها متشابهات
/// قوية، وفق خدمة المتشابهات نفسها المستخدمة في ورقة المتشابهات
/// ([MutashabihatService.hasStrongSimilar]).
///
/// الأداء: فهرس العبارات الثلاثية يُبنى مرة واحدة لكل نسخة
/// بيانات داخل الخدمة، ولا يُعاد بناؤه لكل آية. والنتيجة نفسها
/// تُحفظ مؤقتاً لآخر قائمة آيات طُلبت (صفحة المصحف الحالية)،
/// فإعادة بناء الصفحة — عند الضغط أو التمرير أو تبديل الثيم —
/// لا تعيد حسابها. المفتاح هو هوية القائمة نفسها
/// (`data.pages[page]` كائن ثابت لنفس نسخة البيانات).
QuranData? _cachedData;
List<Ayah>? _cachedAyahs;
Set<int>? _cachedNumbers;

Set<int> mutashabihatAyahNumbers(QuranData data, List<Ayah> ayahs) {
  if (identical(data, _cachedData) &&
      identical(ayahs, _cachedAyahs) &&
      _cachedNumbers != null) {
    return _cachedNumbers!;
  }
  final service = MutashabihatService.instanceFor(data);
  final result = <int>{};
  for (final ayah in ayahs) {
    if (service.hasStrongSimilar(ayah)) {
      result.add(ayah.number);
    }
  }
  _cachedData = data;
  _cachedAyahs = ayahs;
  _cachedNumbers = result;
  return result;
}
