import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/mutashabihat_service.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';
import '../widgets/mutashabihat_sheet.dart';

/// شاشة تصفّح «المتشابهات»: اختيار سورة فيعرض آياتها التي لها شبيهات،
/// أو كتابة رقم آية في سورة فيفتح شبيهاتها مباشرة.
///
/// تعمل دون إنترنت بالكامل — المطابقة من نص القرآن المحلي نفسه.
class MutashabihatScreen extends StatefulWidget {
  const MutashabihatScreen({super.key, required this.data});

  final QuranData data;

  @override
  State<MutashabihatScreen> createState() => _MutashabihatScreenState();
}

class _MutashabihatScreenState extends State<MutashabihatScreen> {
  late Surah _selectedSurah;
  final _ayahNumberController = TextEditingController();
  String? _ayahNumberError;

  @override
  void initState() {
    super.initState();
    // البقرة أول سورة فيها متشابهات كثيرة، فهي بداية مناسبة للتصفح.
    _selectedSurah = widget.data.surah(2);
  }

  @override
  void dispose() {
    _ayahNumberController.dispose();
    super.dispose();
  }

  void _openSimilarOf(Ayah ayah) {
    MutashabihatSheet.show(context, data: widget.data, ayah: ayah);
  }

  /// يفسّر رقماً مكتوباً بالأرقام المشرقية أو الغربية.
  static int? _parseAyahNumber(String input) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    final western = input.trim().split('').map((c) {
      final index = arabicDigits.indexOf(c);
      return index >= 0 ? index.toString() : c;
    }).join();
    return int.tryParse(western);
  }

  void _openByNumber() {
    final number = _parseAyahNumber(_ayahNumberController.text);
    if (number == null ||
        number < 1 ||
        number > _selectedSurah.ayahs.length) {
      setState(() {
        _ayahNumberError =
            'اكتب رقم آية صحيحاً بين ١ و${toArabicDigits(_selectedSurah.ayahs.length)}';
      });
      return;
    }
    setState(() => _ayahNumberError = null);
    final ayah = _selectedSurah.ayahs[number - 1];
    _openSimilarOf(ayah);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final gold = const Color(0xFF8C6D37);
    final green = const Color(0xFF0B3D2E);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المتشابهات'),
        actions: const [ThemeToggleButton()],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'آيات تشترك في عبارات متطابقة أو متقاربة. اختر سورة لتصفّح '
              'آياتها التي لها شبيهات، أو اكتب رقم آية لعرض شبيهاتها مباشرة.',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: DropdownButtonFormField<Surah>(
              value: _selectedSurah,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'السورة',
                border: OutlineInputBorder(),
              ),
              items: widget.data.surahs
                  .map(
                    (surah) => DropdownMenuItem(
                      value: surah,
                      child: Text(
                        '${surah.name} · ${toArabicDigits(surah.ayahs.length)} آية',
                        style: const TextStyle(fontFamily: 'Uthmani', fontSize: 17),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (surah) {
                if (surah == null) return;
                setState(() {
                  _selectedSurah = surah;
                  _ayahNumberError = null;
                });
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ayahNumberController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'رقم الآية في السورة (اختياري)',
                      hintText: 'مثال: ${toArabicDigits(1)}',
                      errorText: _ayahNumberError,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _openByNumber(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _openByNumber,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                  child: const Text('عرض شبيهاتها'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<({Ayah ayah, int count})>>(
              future: Future(
                () => MutashabihatService.instanceFor(widget.data)
                    .ayahsWithSimilar(_selectedSurah),
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final groups = snapshot.data ?? const [];
                if (groups.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'لا توجد آيات متشابهة في هذه السورة',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: groups.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = groups[index];
                    final ayah = entry.ayah;
                    return ListTile(
                      title: Text(
                        ayah.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Uthmani',
                          fontSize: 18,
                        ),
                      ),
                      subtitle: Text(
                        'آية ${toArabicDigits(ayah.numberInSurah)} · '
                        'صفحة ${toArabicDigits(ayah.page)}',
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: gold.withAlpha(isDark ? 60 : 30),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${toArabicDigits(entry.count)} شبيهة',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: gold,
                          ),
                        ),
                      ),
                      onTap: () => _openSimilarOf(ayah),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
