import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import '../../data/prophet_stories_service.dart';
import '../../domain/prophet_story_models.dart';

class ProphetStoryScreen extends StatefulWidget {
  const ProphetStoryScreen({super.key, required this.prophet});

  final ProphetItem prophet;

  @override
  State<ProphetStoryScreen> createState() => _ProphetStoryScreenState();
}

class _ProphetStoryScreenState extends State<ProphetStoryScreen> {
  bool _isKidsMode = false;
  double _fontSize = 18.0;
  int _currentChapterIndex = 0;
  bool _isLoading = true;
  ProphetDetail? _detail;

  // وضع القراءة الغامر: أزرار التحكم تختفي معظم الوقت.
  bool _controlsVisible = true;
  Timer? _hideTimer;
  late final ScrollController _scrollController;

  late final FlutterTts _flutterTts;
  bool _isTtsPlaying = false;
  bool _isTtsPaused = false;
  bool _isTtsLoading = false;
  double _ttsProgress = 0.0;
  double _speechRate = 0.45;
  String _narrationStatusText = 'جاهز للاستماع للفصل';

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _initTts();
    _loadStory();
    // تظهر الأزرار عند الفتح ثم تختفي تلقائياً بعد ٣ ثوانٍ دون تفاعل.
    _startHideTimer();
  }

  /// يبدأ (أو يعيد) عدّاد الإخفاء التلقائي: ٣ ثوانٍ دون تفاعل ثم تُخفى الأزرار.
  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controlsVisible) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  /// يُظهر الأزرار ويعيد عدّاد الإخفاء.
  void _showControls() {
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    _startHideTimer();
  }

  /// ضغطة على نص القصة: إظهار الأزرار إن كانت مخفية، وإخفاؤها إن كانت ظاهرة.
  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  /// عند التمرير للقراءة تبقى الأزرار مخفية.
  void _onScroll() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    }
  }

  /// أي ضغطة على زر من الأزرار الظاهرة تعيد عدّاد الإخفاء من جديد.
  void _onPointerDown() {
    if (_controlsVisible) _startHideTimer();
  }

  void _initTts() {
    _flutterTts = FlutterTts();

    _flutterTts.setStartHandler(() {
      if (mounted) {
        setState(() {
          _isTtsPlaying = true;
          _isTtsPaused = false;
          _isTtsLoading = false;
          _narrationStatusText = 'جاري القراءة الصوتية باللغة العربية...';
        });
      }
    });

    _flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _isTtsPlaying = false;
          _isTtsPaused = false;
          _ttsProgress = 1.0;
          _narrationStatusText = 'اكتملت قراءة الفصل صوتياً';
        });
      }
    });

    _flutterTts.setPauseHandler(() {
      if (mounted) {
        setState(() {
          _isTtsPlaying = false;
          _isTtsPaused = true;
          _narrationStatusText = 'القراءة الصوتية متوقفة مؤقتاً';
        });
      }
    });

    _flutterTts.setContinueHandler(() {
      if (mounted) {
        setState(() {
          _isTtsPlaying = true;
          _isTtsPaused = false;
          _narrationStatusText = 'جاري متابعة القراءة الصوتية...';
        });
      }
    });

    _flutterTts.setCancelHandler(() {
      if (mounted) {
        setState(() {
          _isTtsPlaying = false;
          _isTtsPaused = false;
          _ttsProgress = 0.0;
          _narrationStatusText = 'جاهز للاستماع للفصل';
        });
      }
    });

    _flutterTts.setProgressHandler((String text, int start, int end, String word) {
      if (mounted && text.isNotEmpty) {
        final progress = (start / text.length).clamp(0.0, 1.0);
        setState(() {
          _ttsProgress = progress;
        });
      }
    });

    _flutterTts.setErrorHandler((dynamic msg) {
      if (mounted) {
        setState(() {
          _isTtsPlaying = false;
          _isTtsPaused = false;
          _isTtsLoading = false;
          _narrationStatusText = 'تعذر تشغيل الصوت';
        });
        debugPrint('[ProphetStoryScreen TTS Error]: $msg');
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _scrollController.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  Future<void> _loadStory() async {
    setState(() => _isLoading = true);
    try {
      final detail = await ProphetStoriesService.instance.getProphetStory(widget.prophet.id);
      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل قصة ${widget.prophet.nameAr}: $e')),
        );
      }
    }
  }

  /// Explicitly configures flutter_tts for Arabic before speaking.
  Future<bool> _configureArabicTts() async {
    try {
      final dynamic rawLanguages = await _flutterTts.getLanguages;
      List<String> languages = [];
      if (rawLanguages is List) {
        languages = rawLanguages.map((e) => e.toString()).toList();
      }

      String? selectedLocale;
      final arLocales = languages.where((lang) {
        final norm = lang.replaceAll('_', '-').toLowerCase();
        return norm.startsWith('ar');
      }).toList();

      if (arLocales.isNotEmpty) {
        selectedLocale = arLocales.firstWhere(
          (l) => l.replaceAll('_', '-').toLowerCase() == 'ar-sa',
          orElse: () => arLocales.firstWhere(
            (l) => l.replaceAll('_', '-').toLowerCase() == 'ar-eg',
            orElse: () => arLocales.firstWhere(
              (l) => l.replaceAll('_', '-').toLowerCase() == 'ar-ae',
              orElse: () => arLocales.first,
            ),
          ),
        );
      }

      bool isAvailable = false;
      if (selectedLocale != null) {
        try {
          final avail = await _flutterTts.isLanguageAvailable(selectedLocale);
          if (avail == true || avail == 1 || avail == 'true') {
            isAvailable = true;
          } else {
            isAvailable = true;
          }
        } catch (_) {
          isAvailable = true;
        }
      } else {
        try {
          final checkSa = await _flutterTts.isLanguageAvailable('ar-SA');
          if (checkSa == true || checkSa == 1 || checkSa == 'true') {
            selectedLocale = 'ar-SA';
            isAvailable = true;
          } else {
            final checkAr = await _flutterTts.isLanguageAvailable('ar');
            if (checkAr == true || checkAr == 1 || checkAr == 'true') {
              selectedLocale = 'ar';
              isAvailable = true;
            }
          }
        } catch (_) {}
      }

      if (!isAvailable || selectedLocale == null) {
        if (mounted) {
          _showMissingArabicVoiceDialog();
        }
        return false;
      }

      await _flutterTts.setLanguage(selectedLocale);
      await _flutterTts.setSpeechRate(_speechRate);
      await _flutterTts.setPitch(1.0);
      return true;
    } catch (e) {
      debugPrint('[ProphetStoryScreen] Error configuring Arabic TTS: $e');
      try {
        await _flutterTts.setLanguage('ar-SA');
        await _flutterTts.setSpeechRate(0.45);
        await _flutterTts.setPitch(1.0);
        return true;
      } catch (_) {
        if (mounted) {
          _showMissingArabicVoiceDialog();
        }
        return false;
      }
    }
  }

  void _showMissingArabicVoiceDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.record_voice_over_rounded, color: Color(0xFFC5A059)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'حزمة الصوت العربي غير مثبتة',
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: AndalusianPalette.heading(isDark),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'جهازك لا يحتوي حالياً على حزمة تحويل النص إلى كلام باللغة العربية (Arabic TTS).\n\n'
              'لتشغيل القراءة الصوتية باللغة العربية وتجنب قراءة النص بصوت إنجليزي:\n'
              '١. افتح «إعدادات النظام» (Settings)\n'
              '٢. اختر «إمكانية الوصول» أو «النظام واللغة»\n'
              '٣. ادخل إلى «ضبط تحويل النص إلى كلام» (Text-to-Speech)\n'
              '٤. قم بتنزيل أو اختيار محرك الصوت العربي (Google TTS - العربية).',
              style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: AndalusianPalette.textPrimary(isDark)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'حسناً فهمت',
              style: TextStyle(
                  color: AndalusianPalette.heading(isDark),
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
        );
      },
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'يرجى تفعيل الصوت العربي في ضبط تحويل النص إلى كلام بإعدادات الهاتف.',
        ),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'التعليمات',
          textColor: const Color(0xFFC5A059),
          onPressed: _showMissingArabicVoiceDialog,
        ),
      ),
    );
  }

  Future<void> _toggleTtsForChapter(ProphetChapter chapter) async {
    if (_isTtsPlaying) {
      await _flutterTts.pause();
      if (mounted) {
        setState(() {
          _isTtsPlaying = false;
          _isTtsPaused = true;
          _narrationStatusText = 'القراءة الصوتية متوقفة مؤقتاً';
        });
      }
      return;
    }

    if (_isTtsPaused) {
      if (mounted) {
        setState(() {
          _isTtsPlaying = true;
          _isTtsPaused = false;
          _narrationStatusText = 'جاري متابعة قراءة الفصل...';
        });
      }
      final narration = '${chapter.titleAr}.\n${chapter.contentAr}';
      await _flutterTts.speak(narration);
      return;
    }

    setState(() => _isTtsLoading = true);
    final ok = await _configureArabicTts();
    if (!ok) {
      if (mounted) setState(() => _isTtsLoading = false);
      return;
    }

    final narration = '${chapter.titleAr}.\n${chapter.contentAr}';
    if (mounted) {
      setState(() {
        _isTtsLoading = false;
        _isTtsPlaying = true;
        _isTtsPaused = false;
        _ttsProgress = 0.0;
        _narrationStatusText = 'جاري قراءة الفصل صوتياً...';
      });
    }

    await _flutterTts.speak(narration);
  }

  Future<void> _stopTts() async {
    await _flutterTts.stop();
    if (mounted) {
      setState(() {
        _isTtsPlaying = false;
        _isTtsPaused = false;
        _ttsProgress = 0.0;
        _narrationStatusText = 'جاهز للاستماع للفصل';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final chapters = _detail == null
        ? <ProphetChapter>[]
        : (_isKidsMode ? _detail!.kidsChapters : _detail!.adultChapters);

    final currentChapter = chapters.isNotEmpty && _currentChapterIndex < chapters.length
        ? chapters[_currentChapterIndex]
        : null;

    return Scaffold(
      appBar: _controlsVisible
          ? AppBar(
        // زر رجوع أكبر وأسهل ضغطاً: منطقة لمس أوسع وأيقونة أكبر.
        leadingWidth: 56,
        leading: IconButton(
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_back, size: 28),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          widget.prophet.nameAr,
          style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        actions: [
          // Audio Narration Toggle
          if (currentChapter != null)
            IconButton(
              tooltip: _isTtsPlaying ? 'إيقاف مؤقت للقراءة الصوتية' : 'استماع صوتي للفصل',
              icon: Icon(
                _isTtsPlaying ? Icons.record_voice_over : Icons.record_voice_over_outlined,
                color: _isTtsPlaying ? const Color(0xFFC5A059) : null,
              ),
              onPressed: () {
                _startHideTimer();
                _toggleTtsForChapter(currentChapter);
              },
            ),
          // Toggle Adult / Kids mode
          IconButton(
            tooltip: _isKidsMode ? 'التبديل للقراءة المفصلة' : 'التبديل للقصة المبسطة',
            icon: Icon(_isKidsMode ? Icons.child_care : Icons.menu_book),
            onPressed: () {
              _startHideTimer();
              _stopTts();
              setState(() {
                _isKidsMode = !_isKidsMode;
                _currentChapterIndex = 0;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_isKidsMode
                      ? 'تم التبديل إلى القصة المبسطة'
                      : 'تم التبديل إلى القراءة المفصلة الشاملة'),
                  duration: const Duration(seconds: 1),
                ),
              );
            },
          ),
          // Font size decrease
          IconButton(
            icon: const Icon(Icons.text_decrease),
            onPressed: _fontSize > 14
                ? () {
                    _startHideTimer();
                    setState(() => _fontSize -= 2);
                  }
                : null,
          ),
          // Font size increase
          IconButton(
            icon: const Icon(Icons.text_increase),
            onPressed: _fontSize < 28
                ? () {
                    _startHideTimer();
                    setState(() => _fontSize += 2);
                  }
                : null,
          ),
          const ThemeToggleButton(),
        ],
      )
          : null,
      bottomNavigationBar: (currentChapter != null && (_isTtsPlaying || _isTtsPaused))
          ? _buildTtsBar(currentChapter)
          : null,
      body: Listener(
        onPointerDown: (_) => _onPointerDown(),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          // ضغطة واحدة على نص القصة تُظهر الأزرار أو تُخفيها.
          onTap: _toggleControls,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _detail == null || chapters.isEmpty
                  ? const EmptyState(
                      icon: Icons.auto_stories_outlined,
                      title: 'لا توجد فصول متاحة لهذه القصة',
                      message: 'جرّب قصة نبي آخر من المكتبة الإسلامية.',
                    )
                  : Column(
                      children: [
                        // شريط الوضع وأزرار الفصول: يختفيان مع الأزرار فيتمدد النص.
                        AnimatedSize(
                          duration: const Duration(milliseconds: 250),
                          alignment: Alignment.topCenter,
                          child: _controlsVisible
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildModeBanner(),
                                    _buildChaptersBar(chapters),
                                  ],
                                )
                              : const SizedBox.shrink(),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (currentChapter != null) ...[
                                  _buildChapterCard(currentChapter, chapters.length),
                                  const SizedBox(height: 16),
                                  Visibility(
                                    visible: _controlsVisible,
                                    child: _buildNavigationButtons(chapters.length),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildTtsBar(ProphetChapter chapter) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final percent = (_ttsProgress * 100).toInt();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AndalusianPalette.darkSurface : const Color(0xFF0B3D2E),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(40),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  icon: _isTtsLoading
                      ? const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Color(0xFFC5A059),
                          ),
                        )
                      : Icon(
                          _isTtsPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: const Color(0xFFC5A059),
                          size: 34,
                        ),
                  onPressed: _isTtsLoading ? null : () => _toggleTtsForChapter(chapter),
                ),
                IconButton(
                  tooltip: 'إيقاف تام',
                  icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 26),
                  onPressed: _stopTts,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              chapter.titleAr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${toArabicDigits(percent)}٪',
                            style: const TextStyle(
                              color: Color(0xFFC5A059),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _narrationStatusText,
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<double>(
                  tooltip: 'سرعة القراءة',
                  initialValue: _speechRate,
                  onSelected: (rate) async {
                    setState(() => _speechRate = rate);
                    await _flutterTts.setSpeechRate(rate);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFC5A059).withAlpha(120)),
                    ),
                    child: Text(
                      convertWesternDigits('${_speechRate}x'),
                      style: const TextStyle(
                        color: Color(0xFFC5A059),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 0.35, child: Text('٠.٣٥x - هادئ جداً')),
                    PopupMenuItem(value: 0.45, child: Text('٠.٤٥x - معتدل (افتراضي)')),
                    PopupMenuItem(value: 0.55, child: Text('٠.٥٥x - سريع')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _ttsProgress,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFC5A059)),
                minHeight: 3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeBanner() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: const Color(0xFFC5A059).withAlpha(30),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(
            _isKidsMode ? Icons.auto_awesome : Icons.menu_book,
            size: 18,
            color: AndalusianPalette.heading(isDark),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isKidsMode
                  ? 'أسلوب مبسط وميسر للأطفال والناشئة'
                  : 'قراءة مفصلة وشاملة مع الشواهد والدروس المستفادة',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AndalusianPalette.heading(isDark),
              ),
            ),
          ),
          Text(
            'حجم الخط: ${toArabicDigits(_fontSize.toInt())}',
            style: TextStyle(
                fontSize: 11,
                color: AndalusianPalette.textSecondary(isDark)),
          ),
        ],
      ),
    );
  }

  Widget _buildChaptersBar(List<ProphetChapter> chapters) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: chapters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isSelected = index == _currentChapterIndex;
          return ChoiceChip(
            selected: isSelected,
            label: Text(
              'الفصل ${toArabicDigits(index + 1)}',
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected
                    ? Colors.white
                    : AndalusianPalette.heading(isDark),
              ),
            ),
            selectedColor:
                isDark ? AndalusianPalette.darkPrimary : const Color(0xFF0B3D2E),
            backgroundColor: AndalusianPalette.card(isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isSelected
                    ? (isDark
                        ? AndalusianPalette.darkAccentGold
                        : const Color(0xFF0B3D2E))
                    : (isDark
                        ? AndalusianPalette.darkBorder
                        : const Color(0xFFC5A059)),
              ),
            ),
            onSelected: (selected) {
              if (selected) {
                if (_currentChapterIndex != index) {
                  _stopTts();
                }
                setState(() => _currentChapterIndex = index);
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildChapterCard(ProphetChapter chapter, int totalChapters) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(90)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chapter Title & Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    chapter.titleAr,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AndalusianPalette.heading(isDark),
                    ),
                  ),
                ),
                // أزرار بطاقة الفصل (الصوت والنسخ) تُخفى مع أزرار التحكم.
                Visibility(
                  visible: _controlsVisible,
                  child: IconButton(
                    tooltip: _isTtsPlaying ? 'إيقاف القراءة الصوتية' : 'استماع صوتي للفصل',
                    icon: Icon(
                      _isTtsPlaying ? Icons.record_voice_over : Icons.record_voice_over_outlined,
                      size: 22,
                      color: _isTtsPlaying
                          ? const Color(0xFFC5A059)
                          : AndalusianPalette.heading(isDark),
                    ),
                    onPressed: () => _toggleTtsForChapter(chapter),
                  ),
                ),
                Visibility(
                  visible: _controlsVisible,
                  child: IconButton(
                    tooltip: 'نسخ الفصل',
                    icon: Icon(Icons.copy_rounded, size: 20, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(
                        text: '${chapter.titleAr}\n\n${chapter.contentAr}',
                      ));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ نص الفصل بنجاح')),
                      );
                    },
                  ),
                ),
              ],
            ),
            const Divider(color: Color(0xFFC5A059), height: 20),

            // Chapter Story Content
            Text(
              chapter.contentAr,
              textAlign: TextAlign.justify,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: _fontSize,
                height: 2.1,
                color: AndalusianPalette.textPrimary(isDark),
              ),
            ),

            // Quran References (if any)
            if (chapter.quranReferences.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D2E).withAlpha(12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0B3D2E).withAlpha(50)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.menu_book_rounded,
                            size: 16,
                            color: AndalusianPalette.heading(isDark)),
                        SizedBox(width: 6),
                        Text(
                          'الشواهد القرآنية الكريمة:',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AndalusianPalette.heading(isDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: chapter.quranReferences.map((ref) {
                        return Chip(
                          label: Text(
                            ref,
                            style: TextStyle(
                                fontSize: 12,
                                color: AndalusianPalette.heading(isDark),
                                fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: AndalusianPalette.card(isDark),
                          side: BorderSide(color: const Color(0xFFC5A059).withAlpha(120)),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],

            // Lessons Learned (if any)
            if (chapter.lessonsAr.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFC5A059).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC5A059).withAlpha(80)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline_rounded,
                            size: 18,
                            color: isDark
                                ? AndalusianPalette.darkAccentGold
                                : const Color(0xFF8C6D37)),
                        SizedBox(width: 6),
                        Text(
                          'الدروس والعبر المستفادة:',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: isDark
                                ? AndalusianPalette.darkAccentGold
                                : const Color(0xFF8C6D37),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...chapter.lessonsAr.map((lesson) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• ',
                                style: TextStyle(
                                    color: isDark
                                        ? AndalusianPalette.darkAccentGold
                                        : const Color(0xFF8C6D37),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                            Expanded(
                              child: Text(
                                lesson,
                                style: TextStyle(
                                    fontSize: 14,
                                    color: AndalusianPalette.textPrimary(isDark),
                                    height: 1.5),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationButtons(int totalChapters) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (_currentChapterIndex > 0)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.arrow_forward_ios, size: 14),
            label: const Text('الفصل السابق'),
            onPressed: () {
              _stopTts();
              setState(() => _currentChapterIndex--);
            },
          )
        else
          const SizedBox.shrink(),
        if (_currentChapterIndex < totalChapters - 1)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC5A059),
              foregroundColor: const Color(0xFF0B3D2E),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.arrow_back_ios, size: 14),
            label: const Text('الفصل التالي'),
            onPressed: () {
              _stopTts();
              setState(() => _currentChapterIndex++);
            },
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }
}
