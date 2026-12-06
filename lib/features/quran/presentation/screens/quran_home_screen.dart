import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/quran_audio_service.dart';
import '../../data/quran_repository.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';
import '../providers/quran_providers.dart';
import 'mutashabihat_screen.dart';
import 'quran_audio_manager_screen.dart';
import '../../../hifz/presentation/widgets/voice_search_bottom_sheet.dart';

class QuranHomeScreen extends ConsumerStatefulWidget {
  const QuranHomeScreen({super.key});

  @override
  ConsumerState<QuranHomeScreen> createState() => _QuranHomeScreenState();
}

class _QuranHomeScreenState extends ConsumerState<QuranHomeScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(quranDataProvider);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('القرآن الكريم'),
          ),
          actions: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'الحفظ والمراجعة',
              icon: const Icon(Icons.psychology_outlined),
              onPressed: () => context.push('/hifz'),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'عن المطور',
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => context.push('/about-developer'),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'التلاوات بدون نت (أوفلاين)',
              icon: const Icon(Icons.download_for_offline_outlined),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const QuranAudioManagerScreen(),
                  ),
                );
              },
            ),
            const ThemeToggleButton(),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'السور'),
              Tab(text: 'الأجزاء'),
              Tab(text: 'البحث'),
              Tab(text: 'العلامات'),
            ],
          ),
        ),
        body: dataAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'تعذّر تحميل ملف القرآن.\nتأكد من وجود ${QuranRepository.assetPath}\n\n$error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (data) => TabBarView(
            children: [
              _surahTab(data),
              _juzTab(data),
              _searchTab(data),
              _bookmarksTab(data),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resumeCard() {
    final lastPage = ref.watch(lastReadPageProvider);
    if (lastPage == null) return const SizedBox.shrink();

    return Card(
      child: ListTile(
        leading: const Icon(Icons.bookmark),
        title: const Text('متابعة القراءة'),
        subtitle: Text('صفحة ${toArabicDigits(lastPage)}'),
        onTap: () => _openPage(lastPage),
      ),
    );
  }

  Widget _surahTab(QuranData data) {
    return ListView.builder(
      itemCount: data.surahs.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) return _resumeCard();
        if (index == 1) return _mutashabihatCard(data);
        final surah = data.surahs[index - 2];
        final isMeccan = surah.revelationType == 'Meccan';
        final revelationIcon = isMeccan ? Icons.account_balance : Icons.mosque;
        final revelationLabel = isMeccan ? 'مكية' : 'مدنية';
        final revelationColor = isMeccan ? const Color(0xFF8C6D37) : const Color(0xFF0B3D2E);

        return ListTile(
          leading: CircleAvatar(
            backgroundColor: revelationColor.withAlpha(25),
            child: Icon(
              revelationIcon,
              color: revelationColor,
              size: 20,
            ),
          ),
          title: Text(
            surah.name,
            style: const TextStyle(fontFamily: 'Uthmani', fontSize: 20),
          ),
          subtitle: Row(
            children: [
              Icon(revelationIcon, size: 14, color: revelationColor),
              const SizedBox(width: 4),
              Text(
                'سورة ${toArabicDigits(surah.number)} · $revelationLabel · ${toArabicDigits(surah.ayahs.length)} آية',
                style: TextStyle(color: revelationColor, fontSize: 13),
              ),
            ],
          ),
          trailing: _SurahDownloadButton(surah: surah),
          onTap: () => _openPage(surah.ayahs.first.page),
        );
      },
    );
  }

  /// بطاقة قسم «المتشابهات»: آيات تشترك في عبارات متطابقة أو متقاربة.
  Widget _mutashabihatCard(QuranData data) {
    return Card(
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: Color(0xFF6A1B9A),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.copy_all_rounded, color: Colors.white, size: 20),
        ),
        title: const Text(
          'المتشابهات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: const Text(
          'آيات تشترك في عبارات متطابقة — تصفّحها سورة سورة، أو اضغط على أي آية في المصحف لعرض شبيهاتها',
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MutashabihatScreen(data: data),
            ),
          );
        },
      ),
    );
  }

  Widget _juzTab(QuranData data) {
    return ListView.builder(
      itemCount: QuranRepository.juzCount,
      itemBuilder: (context, index) {
        final juz = index + 1;
        final firstAyah = data.juzs[juz]?.first;
        return ListTile(
          leading: CircleAvatar(child: Text(toArabicDigits(juz))),
          title: Text('الجزء ${toArabicDigits(juz)}'),
          subtitle: firstAyah == null
              ? null
              : Text('يبدأ من ${data.surah(firstAyah.surahNumber).name}'),
          onTap: firstAyah == null ? null : () => _openPage(firstAyah.page),
        );
      },
    );
  }

  Widget _searchTab(QuranData data) {
    final hits = _query.trim().isEmpty
        ? const <QuranSearchHit>[]
        : ref.read(quranRepositoryProvider).search(data, _query);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'ابحث في الآيات (نصاً أو بالصوت)...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'البحث عن الآية بالصوت',
                icon: const Icon(Icons.mic_rounded, color: Color(0xFF0B3D2E)),
                onPressed: () {
                  VoiceSearchBottomSheet.show(context, data);
                },
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Expanded(
          child: _query.trim().isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B3D2E).withAlpha(15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.mic_rounded, size: 48, color: Color(0xFF0B3D2E)),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'البحث الذكي في القرآن الكريم',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B3D2E),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'اكتب نص الآية أو اضغط على زر الميكروفون للبحث الصوتي المباشر',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.black54),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.mic_rounded),
                          label: const Text('بدء البحث الصوتي'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0B3D2E),
                            foregroundColor: const Color(0xFFECE4D1),
                          ),
                          onPressed: () {
                            VoiceSearchBottomSheet.show(context, data);
                          },
                        ),
                      ],
                    ),
                  ),
                )
              : hits.isEmpty
                  ? const Center(child: Text('لا توجد نتائج'))
                  : ListView.builder(
                      itemCount: hits.length,
                      itemBuilder: (context, index) {
                        final hit = hits[index];
                        return ListTile(
                          title: Text(
                            hit.ayah.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'Uthmani', fontSize: 18),
                          ),
                          subtitle: Text(
                            '${hit.surah.name} · آية ${toArabicDigits(hit.ayah.numberInSurah)} · '
                            'صفحة ${toArabicDigits(hit.ayah.page)}',
                          ),
                          onTap: () => _openPage(hit.ayah.page),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _bookmarksTab(QuranData data) {
    final bookmarks = ref.watch(bookmarksProvider);
    if (bookmarks.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد علامات بعد.\nاضغط على أي آية في القارئ لحفظها.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView.builder(
      itemCount: bookmarks.length,
      itemBuilder: (context, index) {
        final bookmark = bookmarks[index];
        final surah = data.surah(bookmark.surahNumber);
        return ListTile(
          leading: const Icon(Icons.bookmark_outline),
          title: Text(
            surah.name,
            style: const TextStyle(fontFamily: 'Uthmani', fontSize: 20),
          ),
          subtitle: Text(
            'آية ${toArabicDigits(bookmark.numberInSurah)} · صفحة ${toArabicDigits(bookmark.page)}',
          ),
          onTap: () => _openPage(bookmark.page),
        );
      },
    );
  }

  void _openPage(int page) => context.push('/quran/page/$page');
}

/// Download button with UI states: cloud_download, progress indicator, and cloud_done.
class _SurahDownloadButton extends StatefulWidget {
  const _SurahDownloadButton({required this.surah});

  final Surah surah;

  @override
  State<_SurahDownloadButton> createState() => _SurahDownloadButtonState();
}

class _SurahDownloadButtonState extends State<_SurahDownloadButton> {
  bool _isDownloaded = false;
  bool _isDownloading = false;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final downloaded = await QuranAudioService.instance.isSurahDownloaded(widget.surah.number);
    if (mounted) setState(() => _isDownloaded = downloaded);
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _progress = 0.0;
    });

    try {
      await QuranAudioService.instance.downloadSurah(
        widget.surah.number,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _isDownloaded = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تنزيل ${widget.surah.name} للاستماع بدون نت'),
            backgroundColor: const Color(0xFF0B3D2E),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل التنزيل: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isDownloading) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            value: _progress > 0 ? _progress : null,
            strokeWidth: 2.5,
            color: const Color(0xFF0B3D2E),
          ),
        ),
      );
    }

    if (_isDownloaded) {
      return IconButton(
        icon: const Icon(Icons.cloud_done, color: Color(0xFF0B3D2E)),
        tooltip: 'تم التنزيل (جاهزة أوفلاين)',
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${widget.surah.name} محملة بالكامل وتعمل بدون إنترنت'),
              duration: const Duration(seconds: 2),
            ),
          );
        },
      );
    }

    return IconButton(
      icon: const Icon(Icons.cloud_download, color: Colors.grey),
      tooltip: 'تنزيل للاستماع بدون نت',
      onPressed: _startDownload,
    );
  }
}

