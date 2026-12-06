import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/features/hifz/data/memorization_store.dart';
import 'package:miqat/features/hifz/data/quiz_generator_service.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'hifz_quiz_screen.dart';

/// Module 3: شاشة إعداد الاختبار الذكي (Quiz Setup Screen)
class HifzQuizSetupScreen extends ConsumerStatefulWidget {
  const HifzQuizSetupScreen({super.key});

  @override
  ConsumerState<HifzQuizSetupScreen> createState() => _HifzQuizSetupScreenState();
}

enum QuizScopeType {
  masteredAndReviewing, // السور المحفوظة وقيد المراجعة
  specificSurah,        // سورة محددة
  specificJuz,          // جزء محدد
  entireQuran,          // كامل القرآن الكريم
}

class _HifzQuizSetupScreenState extends ConsumerState<HifzQuizSetupScreen> {
  QuizScopeType _scopeType = QuizScopeType.masteredAndReviewing;
  int _selectedSurahNumber = 1; // Al-Fatihah
  int _selectedJuzNumber = 1;   // Juz 1
  int _questionCount = 10;      // Default 10

  @override
  Widget build(BuildContext context) {
    final quranDataAsync = ref.watch(quranDataProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text('اختبر حفظك (مسابقات ذكية)'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: const [ThemeToggleButton()],
      ),
      body: quranDataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E))),
        error: (err, _) => Center(child: Text('خطأ في تحميل القرآن:\n$err')),
        data: (data) => _buildBody(data),
      ),
    );
  }

  Widget _buildBody(QuranData data) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner Info
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0B3D2E).withAlpha(15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF0B3D2E).withAlpha(40)),
            ),
            child: const Row(
              children: [
                Icon(Icons.psychology_rounded, size: 32, color: Color(0xFF0B3D2E)),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مولد الاختبارات القرآنية الذكي',
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B3D2E),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'يولد أسئلة متعددة الخيارات بدون إنترنت تشمل: أكمل الآية، الآية السابقة، في أي سورة، والكلمة الناقصة.',
                        style: TextStyle(fontSize: 12.5, color: Colors.black87, height: 1.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Section 1: Scope
          _buildSectionHeader('١. اختر نطاق الاختبار:'),
          const SizedBox(height: 10),

          // Radio 1: Mastered & Reviewing
          _buildScopeTile(
            type: QuizScopeType.masteredAndReviewing,
            title: 'السور المحفوظة وقيد المراجعة',
            subtitle: 'يختبرك فقط في السور المحددة في خريطة حفظك',
            icon: Icons.bookmark_added_rounded,
          ),

          // Radio 2: Specific Surah
          _buildScopeTile(
            type: QuizScopeType.specificSurah,
            title: 'سورة محددة',
            subtitle: 'اختر سورة معينة للاختبار في آياتها',
            icon: Icons.menu_book_rounded,
            extraWidget: _scopeType == QuizScopeType.specificSurah
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DropdownButtonFormField<int>(
                      // ignore: deprecated_member_use
                      value: _selectedSurahNumber,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE5D4A3)),
                        ),
                      ),
                      items: [
                        for (final s in data.surahs)
                          DropdownMenuItem<int>(
                            value: s.number,
                            child: Text(
                              '${toArabicDigits(s.number)}. ${s.name} (${toArabicDigits(s.ayahs.length)} آية)',
                              style: const TextStyle(fontFamily: 'Amiri', fontSize: 16),
                            ),
                          ),
                      ],
                      // ignore: deprecated_member_use
        onChanged: (val) {
                        if (val != null) setState(() => _selectedSurahNumber = val);
                      },
                    ),
                  )
                : null,
          ),

          // Radio 3: Specific Juz
          _buildScopeTile(
            type: QuizScopeType.specificJuz,
            title: 'جزء محدد',
            subtitle: 'اختبار في أحد الأجزاء الثلاثين',
            icon: Icons.layers_rounded,
            extraWidget: _scopeType == QuizScopeType.specificJuz
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DropdownButtonFormField<int>(
                      // ignore: deprecated_member_use
                      value: _selectedJuzNumber,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE5D4A3)),
                        ),
                      ),
                      items: [
                        for (int j = 1; j <= 30; j++)
                          DropdownMenuItem<int>(
                            value: j,
                            child: Text(
                              'الجزء رقم ${toArabicDigits(j)}',
                              style: const TextStyle(fontFamily: 'Amiri', fontSize: 16),
                            ),
                          ),
                      ],
                      // ignore: deprecated_member_use
        onChanged: (val) {
                        if (val != null) setState(() => _selectedJuzNumber = val);
                      },
                    ),
                  )
                : null,
          ),

          // Radio 4: Entire Quran
          _buildScopeTile(
            type: QuizScopeType.entireQuran,
            title: 'كامل القرآن الكريم',
            subtitle: 'تحدي شامل في جميع سور وآيات القرآن',
            icon: Icons.public_rounded,
          ),

          const SizedBox(height: 24),

          // Section 2: Question Count
          _buildSectionHeader('٢. عدد الأسئلة:'),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildCountOption(5),
              const SizedBox(width: 12),
              _buildCountOption(10),
              const SizedBox(width: 12),
              _buildCountOption(15),
            ],
          ),

          const SizedBox(height: 32),

          // Start Quiz Button
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: const Color(0xFFECE4D1),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 2,
            ),
            onPressed: () => _startQuiz(data),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.play_arrow_rounded, size: 24),
                SizedBox(width: 8),
                Text(
                  'ابدأ الاختبار الآن',
                  style: TextStyle(fontFamily: 'Amiri', fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: const Color(0xFFC5A059),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'Amiri',
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0B3D2E),
          ),
        ),
      ],
    );
  }

  Widget _buildScopeTile({
    required QuizScopeType type,
    required String title,
    required String subtitle,
    required IconData icon,
    Widget? extraWidget,
  }) {
    final isSelected = _scopeType == type;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFF0B3D2E).withAlpha(8) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? const Color(0xFF0B3D2E) : const Color(0xFFE5D4A3),
          width: isSelected ? 1.6 : 1.0,
        ),
      ),
      // ignore: deprecated_member_use
      child: RadioListTile<QuizScopeType>(
        value: type,
        // ignore: deprecated_member_use
        groupValue: _scopeType,
        activeColor: const Color(0xFF0B3D2E),
        title: Row(
          children: [
            Icon(icon, size: 20, color: isSelected ? const Color(0xFF0B3D2E) : const Color(0xFF8C6D37)),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? const Color(0xFF0B3D2E) : Colors.black87,
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            if (extraWidget != null) extraWidget,
          ],
        ),
        // ignore: deprecated_member_use
        onChanged: (val) {
          if (val != null) setState(() => _scopeType = val);
        },
      ),
    );
  }

  Widget _buildCountOption(int count) {
    final isSelected = _questionCount == count;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _questionCount = count),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF0B3D2E) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? const Color(0xFF0B3D2E) : const Color(0xFFE5D4A3),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Text(
                toArabicDigits(count),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : const Color(0xFF0B3D2E),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'أسئلة',
                style: TextStyle(
                  fontSize: 12,
                  color: isSelected ? const Color(0xFFECE4D1) : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startQuiz(QuranData data) async {
    List<int> targetSurahNumbers = [];

    switch (_scopeType) {
      case QuizScopeType.masteredAndReviewing:
        final statuses = await MemorizationStore.instance.getAllStatuses();
        for (final entry in statuses.entries) {
          if (entry.value == MemorizationStatus.mastered || entry.value == MemorizationStatus.reviewing) {
            targetSurahNumbers.add(entry.key);
          }
        }
        if (targetSurahNumbers.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('لم تقم بتحديد سور متقنة أو قيد المراجعة في خريطة الحفظ بعد، تم اختبارك في كامل المصحف.'),
                duration: Duration(seconds: 3),
              ),
            );
          }
          targetSurahNumbers = List.generate(114, (i) => i + 1);
        }
        break;

      case QuizScopeType.specificSurah:
        targetSurahNumbers = [_selectedSurahNumber];
        break;

      case QuizScopeType.specificJuz:
        final juzAyahs = data.juzs[_selectedJuzNumber] ?? [];
        final surahsInJuz = juzAyahs.map((a) => a.surahNumber).toSet().toList();
        targetSurahNumbers = surahsInJuz.isNotEmpty ? surahsInJuz : [1];
        break;

      case QuizScopeType.entireQuran:
        targetSurahNumbers = List.generate(114, (i) => i + 1);
        break;
    }

    final questions = QuizGeneratorService.generateQuiz(
      quranData: data,
      targetSurahNumbers: targetSurahNumbers,
      count: _questionCount,
    );

    if (questions.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر توليد الأسئلة للنطاق المحدد، يرجى اختيار نطاق آخر.')),
        );
      }
      return;
    }

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HifzQuizScreen(questions: questions),
        ),
      );
    }
  }
}
