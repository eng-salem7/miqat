import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../../app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import '../../../../core/services/app_audio_service.dart';
import '../../domain/islamic_content.dart';

/// Dedicated comfortable reading screen for Islamic stories with font controls
/// & full Arabic Text-to-Speech (TTS) audio narration.
class StoryDetailsScreen extends StatefulWidget {
  const StoryDetailsScreen({super.key, required this.story});

  final IslamicContent story;

  @override
  State<StoryDetailsScreen> createState() => _StoryDetailsScreenState();
}

class _StoryDetailsScreenState extends State<StoryDetailsScreen> {
  final ScrollController _scrollController = ScrollController();
  double _fontSize = 20.0;
  bool _showBackToTop = false;

  // وضع القراءة الغامر: أزرار التحكم تختفي معظم الوقت.
  bool _controlsVisible = true;
  Timer? _hideTimer;

  late final FlutterTts _flutterTts;
  bool _isTtsPlaying = false;
  bool _isTtsPaused = false;
  bool _isTtsLoading = false;
  double _ttsProgress = 0.0;
  double _speechRate = 0.45;
  String _narrationStatusText = 'جاهز للاستماع بالصوت العربي';

  @override
  void initState() {
    super.initState();
    _initTts();

    _scrollController.addListener(() {
      if (_scrollController.offset > 400 && !_showBackToTop) {
        setState(() => _showBackToTop = true);
      } else if (_scrollController.offset <= 400 && _showBackToTop) {
        setState(() => _showBackToTop = false);
      }
      // عند التمرير للقراءة تبقى الأزرار مخفية.
      if (_controlsVisible) {
        _hideTimer?.cancel();
        setState(() => _controlsVisible = false);
      }
    });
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
          _narrationStatusText = 'اكتملت القراءة الصوتية للقصة';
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
          _narrationStatusText = 'جاهز للاستماع بالصوت العربي';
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
        debugPrint('[StoryDetailsScreen TTS Error]: $msg');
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

  void _scrollToTop() {
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
    );
  }

  /// Extracts and cleans pure Arabic story text, stripping any English fallback lines or raw URLs.
  String _cleanArabicStoryText(String title, String body) {
    final buffer = StringBuffer();
    final trimmedTitle = title.trim();
    if (trimmedTitle.isNotEmpty) {
      buffer.writeln(trimmedTitle);
      buffer.writeln('.');
    }

    final lines = body.split('\n');
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) continue;
      // Skip pure URL lines or English-only meta lines
      if (t.startsWith('http://') || t.startsWith('https://')) continue;
      final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      if (hasArabic) {
        buffer.writeln(t);
      }
    }

    final result = buffer.toString().trim();
    return result.isNotEmpty ? result : body.trim();
  }

  /// Explicitly configures flutter_tts for Arabic before speaking.
  /// Selects available Arabic locale (ar-SA, ar-EG, ar-AE, or ar*).
  /// Sets speechRate = 0.45 and pitch = 1.0.
  /// Returns false if no Arabic voice pack is installed.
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
        // Fallback check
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
      debugPrint('[StoryDetailsScreen] Error configuring Arabic TTS: $e');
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
              '1. افتح «إعدادات النظام» (Settings)\n'
              '2. اختر «إمكانية الوصول» أو «النظام واللغة»\n'
              '3. ادخل إلى «ضبط تحويل النص إلى كلام» (Text-to-Speech)\n'
              '4. قم بتنزيل أو اختيار محرك الصوت العربي (Google TTS - العربية).',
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

  Future<void> _toggleTts() async {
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
          _narrationStatusText = 'جاري متابعة القراءة الصوتية...';
        });
      }
      if (AppAudioService.instance.isPlaying) {
        await AppAudioService.instance.pause();
      }
      final text = _cleanArabicStoryText(widget.story.title, widget.story.contentBody);
      await _flutterTts.speak(text);
      return;
    }

    setState(() => _isTtsLoading = true);
    final ok = await _configureArabicTts();
    if (!ok) {
      if (mounted) setState(() => _isTtsLoading = false);
      return;
    }

    if (AppAudioService.instance.isPlaying) {
      await AppAudioService.instance.pause();
    }

    final text = _cleanArabicStoryText(widget.story.title, widget.story.contentBody);
    if (text.isEmpty) {
      if (mounted) {
        setState(() => _isTtsLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('نص القصة غير متوفر للقراءة الصوتية')),
        );
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isTtsLoading = false;
        _isTtsPlaying = true;
        _isTtsPaused = false;
        _ttsProgress = 0.0;
        _narrationStatusText = 'جاري القراءة الصوتية باللغة العربية...';
      });
    }

    await _flutterTts.speak(text);
  }

  Future<void> _stopTts() async {
    await _flutterTts.stop();
    if (mounted) {
      setState(() {
        _isTtsPlaying = false;
        _isTtsPaused = false;
        _ttsProgress = 0.0;
        _narrationStatusText = 'جاهز للاستماع بالصوت العربي';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor:
          isDark ? AndalusianPalette.darkBg : const Color(0xFFFBF8F1),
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
          widget.story.category.arabicLabel,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: _isTtsPlaying ? 'إيقاف القراءة الصوتية' : 'استماع للقصة (عربي)',
            icon: Icon(
              _isTtsPlaying ? Icons.record_voice_over : Icons.record_voice_over_outlined,
              color: _isTtsPlaying ? const Color(0xFFC5A059) : null,
            ),
            onPressed: () {
              _startHideTimer();
              _toggleTts();
            },
          ),
          IconButton(
            tooltip: 'تكبير الخط',
            icon: const Icon(Icons.text_increase_rounded),
            onPressed: () {
              _startHideTimer();
              if (_fontSize < 32) setState(() => _fontSize += 2);
            },
          ),
          IconButton(
            tooltip: 'تصغير الخط',
            icon: const Icon(Icons.text_decrease_rounded),
            onPressed: () {
              _startHideTimer();
              if (_fontSize > 14) setState(() => _fontSize -= 2);
            },
          ),
          IconButton(
            tooltip: 'نسخ القصة',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              _startHideTimer();
              Clipboard.setData(ClipboardData(
                text: '${widget.story.title}\n\n${widget.story.contentBody}',
              ));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('تم نسخ نص القصة إلى الحافظة بنجاح'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
          const ThemeToggleButton(),
        ],
      )
          : null,
      floatingActionButton: _controlsVisible && _showBackToTop
          ? FloatingActionButton.small(
              onPressed: _scrollToTop,
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: Colors.white,
              tooltip: 'العودة للأعلى',
              child: const Icon(Icons.keyboard_arrow_up_rounded, size: 24),
            )
          : null,
      // شريط الصوت السفلي يُخفى مع الأزرار، إلا أثناء تشغيل الصوت أو إيقافه
      // مؤقتاً فيبقى ظاهراً للتحكم في التشغيل.
      bottomNavigationBar:
          (_controlsVisible || _isTtsPlaying || _isTtsPaused) ? _buildAudioBar() : null,
      body: Listener(
        onPointerDown: (_) => _onPointerDown(),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          // ضغطة واحدة على نص القصة تُظهر الأزرار أو تُخفيها.
          onTap: _toggleControls,
          child: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AndalusianPalette.card(isDark),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFC5A059), width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: AndalusianPalette.heading(isDark).withAlpha(15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: AndalusianPalette.heading(isDark)
                                .withAlpha(40)),
                      ),
                      child: Text(
                        widget.story.category.arabicLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AndalusianPalette.heading(isDark),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.story.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AndalusianPalette.heading(isDark),
                        height: 1.5,
                      ),
                    ),
                    if (widget.story.author != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.bookmark_outline,
                              size: 14,
                              color: isDark
                                  ? AndalusianPalette.darkAccentGold
                                  : const Color(0xFF8C6D37)),
                          const SizedBox(width: 4),
                          Text(
                            widget.story.author!,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AndalusianPalette.darkAccentGold
                                  : const Color(0xFF8C6D37),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Story Content Frame
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark
                      ? AndalusianPalette.darkSurface
                      : const Color(0xFFFDFBF7),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: isDark
                          ? AndalusianPalette.darkBorder
                          : const Color(0xFFE5D4A3),
                      width: 1.2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x08000000),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  widget.story.contentBody,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: _fontSize,
                    height: 2.2,
                    color: AndalusianPalette.textPrimary(isDark),
                  ),
                ),
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
        ),
      ),
    );
  }

  Widget _buildAudioBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final percent = (_ttsProgress * 100).toInt();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFC5A059),
                          ),
                        )
                      : Icon(
                          _isTtsPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_fill,
                          color: const Color(0xFFC5A059),
                          size: 38,
                        ),
                  onPressed: _toggleTts,
                ),
                if (_isTtsPlaying || _isTtsPaused)
                  IconButton(
                    tooltip: 'إيقاف تام',
                    icon: const Icon(
                      Icons.stop_circle_outlined,
                      color: Colors.white70,
                      size: 28,
                    ),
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
                          const Expanded(
                            child: Text(
                              'قراءة صوتية باللغة العربية (TTS)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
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
                              fontSize: 12,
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
                // Speech Rate selector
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
            if (_isTtsPlaying || _isTtsPaused) ...[
              const SizedBox(height: 6),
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
          ],
        ),
      ),
    );
  }
}
