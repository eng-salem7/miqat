import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/mutashabihat_service.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';

/// ورقة سفلية تعرض الآيات المتشابهة لآية معيّنة.
///
/// الاستخدام:
/// ```dart
/// MutashabihatSheet.show(
///   context,
///   data: data,
///   ayah: ayah,
///   onNavigate: (target) { /* الانتقال إلى صفحة الآية */ },
/// );
/// ```
/// إن لم يُمرَّر [onNavigate] يُفتح المصحف على صفحة الآية الشبيهة
/// عبر المسار `/quran/page/:page`.
class MutashabihatSheet extends StatelessWidget {
  const MutashabihatSheet({
    super.key,
    required this.data,
    required this.ayah,
    this.onNavigate,
  });

  final QuranData data;
  final Ayah ayah;

  /// يُستدعى عند الضغط على آية شبيهة. إن كان null يُستخدم التنقل
  /// الافتراضي (دفع شاشة مصحف جديدة على صفحة الآية).
  final ValueChanged<Ayah>? onNavigate;

  static Future<void> show(
    BuildContext context, {
    required QuranData data,
    required Ayah ayah,
    ValueChanged<Ayah>? onNavigate,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MutashabihatSheet(
        data: data,
        ayah: ayah,
        onNavigate: onNavigate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surah = data.surah(ayah.surahNumber);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final gold = const Color(0xFF8C6D37);
    final green = const Color(0xFF0B3D2E);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Colors.grey[400],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'المتشابهات · ${surah.name} · الآية ${toArabicDigits(ayah.numberInSurah)}',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? colorScheme.onSurface : green,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? colorScheme.surfaceContainerHighest
                    : const Color(0xFFFAF7EE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFE5D4A3),
                ),
              ),
              child: Text(
                '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                textAlign: TextAlign.justify,
                style: TextStyle(
                  fontFamily: 'Uthmani',
                  fontSize: 18,
                  height: 1.9,
                  color: isDark ? colorScheme.onSurface : const Color(0xFF1B2E24),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<SimilarAyah>>(
                future: Future(
                  () => MutashabihatService.instanceFor(data)
                      .findSimilar(ayah),
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: CircularProgressIndicator(),
                      ),
                    );
                  }
                  final similars = snapshot.data ?? const <SimilarAyah>[];
                  if (similars.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Text(
                          'لا توجد آيات متشابهة لهذه الآية',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: similars.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final similar = similars[index];
                      return _SimilarAyahCard(
                        similar: similar,
                        gold: gold,
                        onTap: () {
                          Navigator.pop(context);
                          final navigate = onNavigate;
                          if (navigate != null) {
                            navigate(similar.ayah);
                          } else {
                            context.push('/quran/page/${similar.ayah.page}');
                          }
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SimilarAyahCard extends StatelessWidget {
  const _SimilarAyahCard({
    required this.similar,
    required this.gold,
    required this.onTap,
  });

  final SimilarAyah similar;
  final Color gold;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final segments = highlightSharedWords(
      similar.ayah.text,
      similar.sharedWords,
    );

    return Card(
      margin: EdgeInsets.zero,
      color: isDark ? colorScheme.surfaceContainerHighest : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE5D4A3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RichText(
                textAlign: TextAlign.justify,
                text: TextSpan(
                  style: TextStyle(
                    fontFamily: 'Uthmani',
                    fontSize: 18,
                    height: 1.9,
                    color: isDark
                        ? colorScheme.onSurface
                        : const Color(0xFF1B2E24),
                  ),
                  children: [
                    for (final segment in segments)
                      TextSpan(
                        text: segment.text,
                        style: segment.highlighted
                            ? TextStyle(
                                color: gold,
                                fontWeight: FontWeight.bold,
                                backgroundColor:
                                    gold.withAlpha(isDark ? 60 : 35),
                              )
                            : null,
                      ),
                    TextSpan(
                      text: ' ${ayahEndMarker(similar.ayah.numberInSurah)}',
                      style: TextStyle(
                        color: gold,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${similar.surah.name} · آية ${toArabicDigits(similar.ayah.numberInSurah)} · '
                      'صفحة ${toArabicDigits(similar.ayah.page)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: gold.withAlpha(isDark ? 60 : 30),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${toArabicDigits(similar.sharedWordCount)} كلمات مشتركة',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: gold,
                      ),
                    ),
                  ),
                ],
              ),
              if (similar.longestSharedPhrase.length >=
                  MutashabihatService.minPhraseWords) ...[
                const SizedBox(height: 4),
                Text(
                  'العبارة المشتركة: «${similar.longestSharedPhrase.join(' ')}»',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
