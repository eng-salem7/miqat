import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/core/services/app_audio_service.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

/// Module 2: سجل «أخطائي» (Mistakes Log Screen)
/// Displays words struggled with during recitation, grouped by Surah,
/// with direct navigation to the Ayah and mastery dismissal.
class MistakesLogScreen extends StatefulWidget {
  const MistakesLogScreen({super.key});

  @override
  State<MistakesLogScreen> createState() => _MistakesLogScreenState();
}

class _MistakesLogScreenState extends State<MistakesLogScreen> {
  final MistakesStore _store = MistakesStore.instance;

  List<HifzMistake> _mistakes = [];
  bool _isLoading = true;

  /// معرّف الخطأ الذي يُشغَّل تسجيله الصوتي حالياً، أو null.
  String? _playingMistakeId;

  @override
  void initState() {
    super.initState();
    _loadMistakes();
    _store.countNotifier.addListener(_loadMistakes);
  }

  @override
  void dispose() {
    _store.countNotifier.removeListener(_loadMistakes);
    if (_playingMistakeId != null) {
      AppAudioService.instance.stop();
    }
    super.dispose();
  }

  /// يشغّل تسجيل الجلسة الصوتي المرتبط بالخطأ أو يوقفه.
  /// الملف تسجيل الجلسة كاملة (وليس مقطع الكلمة وحدها)، فيسمع
  /// المستخدم قراءته عند موضع الخطأ ضمن سياقها.
  Future<void> _togglePlayMistakeAudio(HifzMistake mistake) async {
    if (mistake.audioPath.isEmpty) return;
    if (_playingMistakeId == mistake.id) {
      await AppAudioService.instance.stop();
      if (mounted) setState(() => _playingMistakeId = null);
      return;
    }
    final file = File(mistake.audioPath);
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ملف التسجيل الصوتي غير موجود على الجهاز.'),
          ),
        );
      }
      return;
    }
    try {
      await AppAudioService.instance.playSource(
        AudioSource.file(
          mistake.audioPath,
          tag: MediaItem(
            id: 'mistake_${mistake.id}',
            title: 'تسجيل التسميع — ${mistake.wordText}',
            artist: 'ميقات',
          ),
        ),
        contextId: 'mistake_${mistake.id}',
      );
      if (mounted) setState(() => _playingMistakeId = mistake.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تشغيل التسجيل: $e')),
        );
      }
    }
  }

  Future<void> _loadMistakes() async {
    final list = await _store.getMistakes();
    if (mounted) {
      setState(() {
        _mistakes = list;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Group mistakes by Surah
    final Map<int, List<HifzMistake>> grouped = {};
    for (final m in _mistakes) {
      grouped.putIfAbsent(m.surahId, () => []).add(m);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text('سجل أخطائي في التسميع'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: [
          if (_mistakes.isNotEmpty)
            IconButton(
              tooltip: 'مسح الكل',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: _confirmClearAll,
            ),
          const ThemeToggleButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E)))
          : _mistakes.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: grouped.keys.length,
                  itemBuilder: (context, index) {
                    final surahId = grouped.keys.elementAt(index);
                    final surahMistakes = grouped[surahId]!;
                    final surahName = surahMistakes.first.surahName;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE5D4A3)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(8),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Surah Header
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFAF7EE),
                              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.menu_book_rounded, color: Color(0xFF0B3D2E), size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      surahName,
                                      style: const TextStyle(
                                        fontFamily: 'Amiri',
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0B3D2E),
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD32F2F).withAlpha(20),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${toArabicDigits(surahMistakes.length)} أخطاء',
                                    style: const TextStyle(
                                      color: Color(0xFFD32F2F),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFE5D4A3)),

                          // Mistake Items
                          for (int i = 0; i < surahMistakes.length; i++) ...[
                            _buildMistakeTile(surahMistakes[i]),
                            if (i < surahMistakes.length - 1)
                              const Divider(height: 1, indent: 16, endIndent: 16, color: Color(0xFFF0EAE1)),
                          ],
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildMistakeTile(HifzMistake mistake) {
    final dateFormat = DateFormat('yyyy/MM/dd - hh:mm a');
    final formattedDate = dateFormat.format(mistake.timestamp);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Word Badge (highlighted in red)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFFCDD2)),
                ),
                child: Text(
                  mistake.wordText,
                  style: const TextStyle(
                    fontFamily: 'Uthmani',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFD32F2F),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الآية رقم ${toArabicDigits(mistake.ayahNumber)} · صفحة ${toArabicDigits(mistake.page)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B2E24),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formattedDate,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // تفاصيل الخطأ: نوعه، وما قيل، وملاحظة التجويد، وتقدم المراجعة.
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (mistake.type != HifzMistakeType.unknown)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    mistake.type.label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFD32F2F),
                    ),
                  ),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF7EE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE5D4A3)),
                ),
                child: Text(
                  'صحيحة متتالية: ${toArabicDigits(mistake.consecutiveCorrect)} / ٣',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF8C6D37),
                  ),
                ),
              ),
            ],
          ),
          if (mistake.spokenText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'قيل: "${mistake.spokenText}"',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFFB71C1C),
                height: 1.5,
              ),
            ),
          ],
          if (mistake.tajweedNote.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              mistake.tajweedNote,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF6D4C41),
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 10),

          // Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Play the session recording for this mistake, when one
              // was captured (the file holds the whole session, so the
              // user hears the recitation in context).
              if (mistake.audioPath.isNotEmpty)
                TextButton.icon(
                  icon: Icon(
                    _playingMistakeId == mistake.id
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                    size: 16,
                    color: const Color(0xFF0B3D2E),
                  ),
                  label: Text(
                    _playingMistakeId == mistake.id
                        ? 'إيقاف التسجيل'
                        : 'استمع لتسجيلي',
                    style: const TextStyle(
                      color: Color(0xFF0B3D2E),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () => _togglePlayMistakeAudio(mistake),
                ),
              if (mistake.audioPath.isNotEmpty) const SizedBox(width: 8),
              // Go to Ayah
              TextButton.icon(
                icon: const Icon(Icons.open_in_new_rounded, size: 16, color: Color(0xFF0B3D2E)),
                label: const Text('انتقال للآية', style: TextStyle(color: Color(0xFF0B3D2E), fontSize: 13)),
                onPressed: () {
                  context.push('/quran/page/${mistake.page}');
                },
              ),
              const SizedBox(width: 8),
              // Recite this ayah now
              TextButton.icon(
                icon: const Icon(Icons.mic_rounded, size: 16, color: Color(0xFF1565C0)),
                label: const Text('سمّع الآن', style: TextStyle(color: Color(0xFF1565C0), fontSize: 13, fontWeight: FontWeight.bold)),
                onPressed: () {
                  context.push(
                    '/hifz/tasmee?surah=${mistake.surahId}&fromAyah=${mistake.ayahNumber}&toAyah=${mistake.ayahNumber}',
                  );
                },
              ),
              const SizedBox(width: 8),
              // Mark one correct review (3 in a row masters the word)
              OutlinedButton.icon(
                icon: const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF2E7D32)),
                label: const Text('أتقنتها', style: TextStyle(color: Color(0xFF2E7D32), fontSize: 13, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF2E7D32)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  final mastered = await _store.markCorrect(mistake.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(mastered
                            ? 'بارك الله فيك، أتقنت الكلمة 3 مرات وحُذفت من سجل الأخطاء.'
                            : 'أحسنت! سُجلت إجابة صحيحة — أجب صحيحاً 3 مرات متتالية ليتقن الخطأ ويزول.'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0B3D2E).withAlpha(15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline_rounded,
                size: 64,
                color: Color(0xFF0B3D2E),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'ما شاء الله! لا توجد أخطاء مسجلة',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0B3D2E),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'أثناء القراءة في «وضع التسميع»، يمكنك الضغط مطولاً على أي كلمة تعثرت فيها لإضافتها تلقائياً إلى هذا السجل ومراجعتها لاحقاً.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.black54,
                height: 1.6,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _confirmClearAll() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح سجل الأخطاء بالكامل'),
          content: const Text('هل أنت متأكد من رغبتك في حذف جميع الأخطاء المسجلة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD32F2F)),
              onPressed: () async {
                Navigator.pop(ctx);
                await _store.clearAll();
              },
              child: const Text('تأكيد المسح', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
