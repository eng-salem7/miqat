import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/comprehensive_adhkar_data.dart';
import '../../domain/adhkar_models.dart';

/// Screen displaying the list of Adhkar for a specific category with interactive counters.
class AdhkarReadingScreen extends StatefulWidget {
  const AdhkarReadingScreen({super.key, required this.category});

  final AdhkarCategoryItem category;

  @override
  State<AdhkarReadingScreen> createState() => _AdhkarReadingScreenState();
}

class _AdhkarReadingScreenState extends State<AdhkarReadingScreen> {
  late final List<DetailedDhikr> _adhkar;
  final Map<String, int> _counts = {};

  @override
  void initState() {
    super.initState();
    _adhkar = allDetailedAdhkar
        .where((d) => d.categoryId == widget.category.id)
        .toList();
    for (final dhikr in _adhkar) {
      _counts[dhikr.id] = 0;
    }
  }

  void _increment(DetailedDhikr dhikr) {
    final current = _counts[dhikr.id] ?? 0;
    if (current >= dhikr.target) return; // already completed

    final next = current + 1;
    setState(() {
      _counts[dhikr.id] = next;
    });

    if (next == dhikr.target) {
      // Completed this dhikr -> Heavy Haptic Vibration
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _resetAll() {
    setState(() {
      for (final dhikr in _adhkar) {
        _counts[dhikr.id] = 0;
      }
    });
    HapticFeedback.mediumImpact();
  }

  String _toArabic(int n) {
    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((char) {
      final d = int.tryParse(char);
      return d != null ? arabicDigits[d] : char;
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final completedCount = _adhkar.where((d) => (_counts[d.id] ?? 0) >= d.target).length;
    final totalCount = _adhkar.length;
    final progress = totalCount > 0 ? completedCount / totalCount : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F1),
      appBar: AppBar(
        title: Text(
          widget.category.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'إعادة تصفير جميع العدادات',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _resetAll,
          ),
          const ThemeToggleButton(),
        ],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            // Top Session Progress Header
            Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFC5A059).withAlpha(90)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              completedCount == totalCount
                                  ? Icons.check_circle_rounded
                                  : Icons.pie_chart_outline_rounded,
                              color: completedCount == totalCount
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFF0B3D2E),
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                completedCount == totalCount
                                    ? 'أكملت جميع الأذكار، تقبل الله!'
                                    : 'الإنجاز: ${_toArabic(completedCount)} من ${_toArabic(totalCount)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: completedCount == totalCount
                                      ? const Color(0xFF2E7D32)
                                      : const Color(0xFF0B3D2E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(progress * 100).toInt()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF8C6D37),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE5D4A3).withAlpha(100),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        completedCount == totalCount
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFF0B3D2E),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Adhkar Cards List
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: _adhkar.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final dhikr = _adhkar[index];
                  final current = _counts[dhikr.id] ?? 0;
                  final isDone = current >= dhikr.target;

                  return _DhikrCard(
                    dhikr: dhikr,
                    currentCount: current,
                    isDone: isDone,
                    onTap: () => _increment(dhikr),
                    toArabic: _toArabic,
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

class _DhikrCard extends StatelessWidget {
  const _DhikrCard({
    required this.dhikr,
    required this.currentCount,
    required this.isDone,
    required this.onTap,
    required this.toArabic,
  });

  final DetailedDhikr dhikr;
  final int currentCount;
  final bool isDone;
  final VoidCallback onTap;
  final String Function(int) toArabic;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: isDone ? Colors.white.withAlpha(200) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDone
              ? const Color(0xFF2E7D32).withAlpha(120)
              : const Color(0xFFC5A059).withAlpha(100),
          width: isDone ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDone ? Colors.transparent : const Color(0x0C000000),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Dhikr Arabic Text
                Text(
                  dhikr.text,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 20,
                    height: 2.0,
                    color: isDone ? Colors.black54 : const Color(0xFF1B2E24),
                    fontWeight: isDone ? FontWeight.normal : FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 12),

                // Virtue / Reward container (فضل الذكر)
                if (dhikr.virtue.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F2E4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFC5A059).withAlpha(60)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.stars_rounded,
                          size: 18,
                          color: Color(0xFFB8860B),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            dhikr.virtue,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B5324),
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Footer: Reference and Interactive Counter Button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (dhikr.reference.isNotEmpty)
                      Expanded(
                        child: Text(
                          dhikr.reference,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    const SizedBox(width: 8),

                    // Interactive Counter Badge / Button
                    GestureDetector(
                      onTap: onTap,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDone
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFF0B3D2E),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: isDone
                                  ? const Color(0x332E7D32)
                                  : const Color(0x330B3D2E),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isDone ? Icons.check_circle_rounded : Icons.touch_app_rounded,
                              size: 18,
                              color: isDone
                                  ? Colors.white
                                  : const Color(0xFFE0C37D),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isDone
                                  ? 'اكتمل (${toArabic(dhikr.target)})'
                                  : '${toArabic(currentCount)} / ${toArabic(dhikr.target)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
