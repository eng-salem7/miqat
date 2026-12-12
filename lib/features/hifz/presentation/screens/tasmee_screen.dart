import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/features/hifz/data/arabic_speech_pack.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_session.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import 'package:miqat/services/misbar_recitation_service.dart';

/// شاشة التسميع — واجهة رقيقة فوق [TasmeeSessionController].
///
/// كل منطق التسميع (الاستماع، المتابعة، كشف الخطأ، التنبيه،
/// التسجيل، مسبار) في وحدة التحكم؛ هذه الشاشة تعرض حالتها فقط.
/// يختار المستخدم النطاق، ثم يسمّع بالصوت فتظهر الآيات كلمة
/// كلمة مع قراءته (تظليل حي أثناء التلاوة، وتثبيت عند النتيجة
/// النهائية)، ويُنبَّه فوراً على الخطأ (صوت + اهتزاز + لافتة
/// حمراء) في موضعه، وتُسجَّل الأخطاء في «أخطائي».
///
/// للتسميع زرّان صريحان: «أوف لاين» الأساسي والافتراضي،
/// و«أون لاين» زر آخر مستقل. لا انتقال تلقائياً بينهما؛ إن
/// تعذّر الوضع المضغوط ينتقل التسميع فوراً إلى «نمط مسبار»
/// التفاعلي دون توقف، ويستطيع المستخدم ضغط الزر الآخر.
class TasmeeScreen extends ConsumerStatefulWidget {
  const TasmeeScreen({
    super.key,
    this.surahNumber = 1,
    this.fromAyah,
    this.toAyah,
    this.juzNumber,
  });

  /// السورة الافتراضية (1 = الفاتحة).
  final int surahNumber;

  /// نطاق الآيات داخل السورة (شامل)، أو null لكامل السورة.
  final int? fromAyah;
  final int? toAyah;

  /// الجزء الافتراضي إن حُدد (يقدَّم على السورة).
  final int? juzNumber;

  @override
  ConsumerState<TasmeeScreen> createState() => _TasmeeScreenState();
}

enum _TasmeeScope { surah, juz }

class _TasmeeScreenState extends ConsumerState<TasmeeScreen> {
  late _TasmeeScope _scope;
  late int _selectedSurah;
  late int _selectedJuz;
  int _fromAyah = 1;
  int _toAyah = 7;

  late final TasmeeListener _listener;
  late final TasmeeSessionController _controller;
  late final AudioPlayer _beepPlayer;
  bool _beepReady = false;

  @override
  void initState() {
    super.initState();
    _listener = TasmeeListener(recognizer: SpeechToTextRecognizer());
    _controller = TasmeeSessionController(
      listener: _listener,
      onMistake: _logMistake,
      onErrorAlert: _playErrorAlert,
    );
    _scope = widget.juzNumber != null ? _TasmeeScope.juz : _TasmeeScope.surah;
    _selectedSurah = widget.surahNumber.clamp(1, 114);
    _selectedJuz = widget.juzNumber?.clamp(1, 30) ?? 1;
    _fromAyah = widget.fromAyah ?? 1;
    _toAyah = widget.toAyah ?? 7;

    _beepPlayer = AudioPlayer();
    unawaited(
      _beepPlayer
          .setAsset('assets/audio/tasmee_error.wav')
          .then((_) => _beepReady = true)
          .catchError((_) => false),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
    });
  }

  /// تنبيه الخطأ: صفارة قصيرة + اهتزاز قوي. أي عطل في الصوت
  /// لا يوقف الجلسة أبداً — التنبيه البصري موجود دائماً.
  void _playErrorAlert() {
    HapticFeedback.heavyImpact();
    if (!_beepReady) return;
    unawaited(
      _beepPlayer
          .seek(Duration.zero)
          .then((_) => _beepPlayer.play())
          .catchError((_) => false),
    );
  }

  Future<void> _logMistake({
    required RecitationWordResult result,
    required String audioPath,
    required String surahName,
  }) async {
    try {
      await MistakesStore.instance.recordRecitationMistake(
        surahId: result.token.surahNumber,
        surahName: surahName,
        ayahNumber: result.token.ayahNumber,
        page: result.token.page,
        wordIndex: result.token.wordIndexInAyah,
        wordText: result.token.rawWord,
        type: switch (result.errorType) {
          RecitationErrorType.substituted => HifzMistakeType.substituted,
          RecitationErrorType.skipped => HifzMistakeType.skipped,
          _ => HifzMistakeType.unknown,
        },
        spokenText: result.spokenWord ?? '',
        tajweedNote: result.tajweedNote ?? '',
        audioPath: audioPath,
        editDistance: result.editDistance,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller.dispose();
    _listener.dispose();
    _beepPlayer.dispose();
    super.dispose();
  }

  // ---------- بناء النطاق وبدء الجلسة ----------

  List<Ayah> _buildAyahs(QuranData data) {
    if (_scope == _TasmeeScope.juz) {
      return List<Ayah>.from(data.juzs[_selectedJuz] ?? const <Ayah>[]);
    }
    final surah = data.surah(_selectedSurah);
    final from = _fromAyah.clamp(1, surah.ayahs.length);
    final to = _toAyah.clamp(from, surah.ayahs.length);
    return surah.ayahs.sublist(from - 1, to);
  }

  Future<void> _startSession(
    QuranData data, {
    TasmeeSpeechMode mode = TasmeeSpeechMode.offlineOnly,
  }) async {
    final ayahs = _buildAyahs(data);
    if (ayahs.isEmpty) return;
    final startsWithBasmala =
        ayahs.first.numberInSurah == 1 &&
        data.surah(ayahs.first.surahNumber).basmala != null;
    await _controller.startSession(
      ayahs: ayahs,
      quranData: data,
      surahNumber: _scope == _TasmeeScope.juz
          ? ayahs.first.surahNumber
          : _selectedSurah,
      surahName: _scope == _TasmeeScope.juz
          ? 'الجزء ${toArabicDigits(_selectedJuz)}'
          : data.surah(_selectedSurah).name,
      startsWithBasmala: startsWithBasmala,
      mode: mode,
    );
  }

  void _showHint() {
    final hint = _controller.hintCurrent();
    if (hint == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(hint),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---------- الواجهة ----------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quranDataAsync = ref.watch(quranDataProvider);
    return Scaffold(
      backgroundColor: isDark
          ? AndalusianPalette.darkBg
          : const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text('التسميع بالصوت'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: [
          if (_controller.phase == TasmeeSessionPhase.active)
            IconButton(
              tooltip: 'إنهاء الجلسة',
              icon: const Icon(Icons.stop_rounded),
              onPressed: () => _controller.stopSession(),
            ),
          const ThemeToggleButton(),
        ],
      ),
      body: quranDataAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: Color(0xFF0B3D2E)),
        ),
        error: (err, _) => Center(child: Text('خطأ في تحميل القرآن:\n$err')),
        data: (data) => ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            if (_controller.showPackGate) return _buildArabicPackGate(data);
            return switch (_controller.phase) {
              TasmeeSessionPhase.setup => _buildSetup(data),
              TasmeeSessionPhase.active => _buildSession(data),
              TasmeeSessionPhase.finished => _buildSummary(),
            };
          },
        ),
      ),
    );
  }

  /// بطاقة حالة الحزمة العربية في إعدادات التسميع.
  Widget _buildPackStatusCard() {
    final scheme = Theme.of(context).colorScheme;
    switch (_controller.packStatus) {
      case ArabicPackStatus.checking:
      case ArabicPackStatus.unknown:
        return Card(
          elevation: 0,
          color: scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'جارٍ فحص الحزمة العربية…',
                    style: TextStyle(fontSize: 14, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.installed:
        return Card(
          elevation: 0,
          color: scheme.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'الحزمة العربية مثبّتة — زر «أوف لاين» جاهز دون إنترنت',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'أعد الفحص',
                  icon: Icon(
                    Icons.refresh_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                  onPressed: () => _controller.refreshPackStatus(),
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.unsupported:
        return Card(
          elevation: 0,
          color: scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.devices_rounded, color: scheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'التعرف الصوتي غير متوفر على هذا الجهاز — التسميع متاح بنمط مسبار فقط.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case ArabicPackStatus.notInstalled:
        return Card(
          elevation: 0,
          color: scheme.errorContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'الحزمة العربية غير مثبّتة — زر «أوف لاين» لن يعمل حتى تنزّلها، وزر «أون لاين» متاح بالإنترنت.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          fontWeight: FontWeight.bold,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('تنزيل الحزمة العربية'),
                  onPressed: () async {
                    final opened = await _controller.openPackDownload();
                    if (!opened && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تعذّر فتح صفحة التنزيل تلقائياً — افتحها يدوياً: '
                            '${ArabicSpeechPack.manualSettingsPath}',
                          ),
                          backgroundColor: const Color(0xFFD32F2F),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 8),
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'التنزيل يحتاج إنترنت مرة واحدة فقط، وبعده يعمل زر «أوف لاين» دون إنترنت تماماً.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
    }
  }

  /// شاشة التنزيل: تظهر بدل إعدادات التسميع عندما لا توجد لغة
  /// عربية في التعرف الصوتي على الجهاز أصلاً. الخيارات: تنزيل
  /// الحزمة، أو إعادة الفحص بعد التنزيل، أو المتابعة بنمط مسبار.
  Widget _buildArabicPackGate(QuranData data) {
    final scheme = Theme.of(context).colorScheme;
    final steps = ArabicSpeechPack.downloadSteps;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.language_rounded,
                  size: 44,
                  color: scheme.onErrorContainer,
                ),
                const SizedBox(height: 10),
                Text(
                  'التسميع الصوتي يحتاج الحزمة العربية',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'حزمة التعرف الصوتي العربية دون إنترنت غير مثبّتة على جهازك، فلن يسمع التطبيق تلاوتك. التطبيق لا يستطيع تنزيل الحزمة بنفسه لأنها حزمة نظام، لكنه يفتح لك صفحة التنزيل الرسمية — نزّلها مرة واحدة وسيعمل التسميع بعدها دون إنترنت تماماً.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.7,
                    color: scheme.onErrorContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'خطوات التنزيل:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            color: scheme.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            toArabicDigits(i + 1),
                            style: TextStyle(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            steps[i],
                            style: const TextStyle(fontSize: 13, height: 1.7),
                          ),
                        ),
                      ],
                    ),
                    if (i < steps.length - 1) const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.download_rounded),
            label: const Text(
              'تنزيل الحزمة العربية',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              final opened = await _controller.openPackDownload();
              if (!opened && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تعذّر فتح صفحة التنزيل تلقائياً — افتحها يدوياً: '
                      '${ArabicSpeechPack.manualSettingsPath}',
                    ),
                    backgroundColor: const Color(0xFFD32F2F),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 8),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('أعد الفحص'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              final installed = await _controller.refreshPackStatus();
              if (!mounted) return;
              if (installed) {
                _controller.hidePackGate();
                await _startSession(data);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'الحزمة العربية ما زالت غير مثبّتة — أكمل التنزيل من صفحة الإعدادات ثم أعد الفحص.',
                    ),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 4),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            icon: const Icon(Icons.quiz_rounded),
            label: const Text('متابعة بنمط مسبار (بدون صوت)'),
            onPressed: () async {
              _controller.hidePackGate();
              // ابدأ الجلسة ثم حوّلها إلى مسبار فوراً.
              await _startSession(data);
              _controller.switchToMisbar();
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'التنزيل يحتاج إنترنت مرة واحدة فقط. وإن لم تُفتح صفحة التنزيل تلقائياً، افتحها يدوياً: إعدادات النظام > النظام > اللغات والإدخال > الإدخال الصوتي > التعرف على الكلام دون إنترنت > العربية.',
            style: TextStyle(fontSize: 12, height: 1.7),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSetup(QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surah = data.surah(_selectedSurah);
    final ayahCount = surah.ayahs.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AndalusianPalette.heading(isDark).withAlpha(15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AndalusianPalette.heading(isDark).withAlpha(40),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'سمّع من حفظك، والآيات تظهر كلمة كلمة',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AndalusianPalette.heading(isDark),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'اختر سورة أو جزءاً أو نطاق آيات، ثم اضغط «تسميع أوف لاين» أو «تسميع أون لاين» وابدأ القراءة من حفظك. الكلمة لا تظهر إلا بعد نطقها الصحيح، وإن أخطأت نبهك التطبيق في موضع الخطأ.',
                  style: TextStyle(fontSize: 13, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'نطاق التسميع:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          SegmentedButton<_TasmeeScope>(
            segments: const [
              ButtonSegment(
                value: _TasmeeScope.surah,
                label: Text('سورة'),
                icon: Icon(Icons.menu_book_rounded),
              ),
              ButtonSegment(
                value: _TasmeeScope.juz,
                label: Text('جزء'),
                icon: Icon(Icons.auto_stories_rounded),
              ),
            ],
            selected: {_scope},
            onSelectionChanged: (selected) {
              setState(() => _scope = selected.first);
            },
          ),
          const SizedBox(height: 16),
          if (_scope == _TasmeeScope.surah) ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedSurah,
              decoration: const InputDecoration(
                labelText: 'السورة',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final s in data.surahs)
                  DropdownMenuItem(
                    value: s.number,
                    child: Text(
                      '${s.name} (${toArabicDigits(s.ayahs.length)} آية)',
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                final count = data.surah(value).ayahs.length;
                setState(() {
                  _selectedSurah = value;
                  _fromAyah = 1;
                  _toAyah = count;
                });
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _fromAyah.clamp(1, ayahCount),
                    decoration: const InputDecoration(
                      labelText: 'من الآية',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var i = 1; i <= ayahCount; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(toArabicDigits(i)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _fromAyah = value;
                        if (_toAyah < _fromAyah) _toAyah = _fromAyah;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _toAyah.clamp(_fromAyah, ayahCount),
                    decoration: const InputDecoration(
                      labelText: 'إلى الآية',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var i = _fromAyah; i <= ayahCount; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(toArabicDigits(i)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _toAyah = value);
                    },
                  ),
                ),
              ],
            ),
          ] else ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedJuz,
              decoration: const InputDecoration(
                labelText: 'الجزء',
                border: OutlineInputBorder(),
              ),
              items: [
                for (var i = 1; i <= 30; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text('الجزء ${toArabicDigits(i)}'),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _selectedJuz = value);
              },
            ),
          ],
          const SizedBox(height: 24),
          _buildPackStatusCard(),
          const SizedBox(height: 16),
          const Text(
            'ابدأ التسميع:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.wifi_off_rounded),
                  label: const Text(
                    'تسميع أوف لاين',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3D2E),
                    foregroundColor: const Color(0xFFECE4D1),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      _startSession(data, mode: TasmeeSpeechMode.offlineOnly),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.wifi_rounded),
                  label: const Text(
                    'تسميع أون لاين',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1565C0),
                    side: const BorderSide(
                      color: Color(0xFF1565C0),
                      width: 1.4,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      _startSession(data, mode: TasmeeSpeechMode.onlineOnly),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '«أوف لاين» هو الأساسي: يعمل دون إنترنت بعد تنزيل الحزمة العربية مرة واحدة، وصوتك يبقى على جهازك. «أون لاين» زر مستقل يحتاج إنترنت ويعمل حتى دون الحزمة. لا ينتقل التطبيق بينهما تلقائياً.',
            style: TextStyle(
              fontSize: 12,
              color: AndalusianPalette.textSecondary(isDark),
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            'ملاحظات النطق والتجويد في التسميع آلية وقد تخطئ، ولا تغني عن القراءة على معلّم متقن. صوتك يُعالج على جهازك في وضع أوف لاين، وعبر خدمة التعرف الصوتي عند الأونلاين. تحليل التجويد هنا بداية تدريجية فقط: قواعد نصية وزمنية بسيطة قابلة للقياس (طول المد والغنة تقديرياً من توقيت النتائج الجزئية)، وليس تحليلاً صوتياً كاملاً.',
            style: TextStyle(
              fontSize: 12,
              color: AndalusianPalette.textSecondary(isDark),
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSession(QuranData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = _controller;
    final progress = c.progress;
    final currentAyah = c.currentAyah;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _scope == _TasmeeScope.juz
                        ? 'الجزء ${toArabicDigits(_selectedJuz)}'
                        : data.surah(_selectedSurah).name,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AndalusianPalette.heading(isDark),
                    ),
                  ),
                  Text(
                    'الكلمة ${toArabicDigits(c.currentIndex + 1)} من ${toArabicDigits(c.totalWords)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AndalusianPalette.darkAccentGold
                          : const Color(0xFF8C6D37),
                      fontWeight: FontWeight.bold,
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
                  backgroundColor: isDark
                      ? AndalusianPalette.darkBorder
                      : Colors.grey[200],
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFC5A059),
                  ),
                ),
              ),
              if (currentAyah != null) ...[
                const SizedBox(height: 6),
                Text(
                  'الآية الحالية: ${toArabicDigits(currentAyah.numberInSurah)} · صفحة ${toArabicDigits(currentAyah.page)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AndalusianPalette.textSecondary(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (c.activeAlert != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF3D0C0C) : const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF7F1D1D)
                    : const Color(0xFFFFCDD2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFD32F2F),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.activeAlert!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFFF8A80)
                              : const Color(0xFFB71C1C),
                        ),
                      ),
                    ),
                  ],
                ),
                if (c.activeTajweedNote != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    c.activeTajweedNote!,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFFD7CCC8)
                          : const Color(0xFF6D4C41),
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (c.uncertainBanner != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF3A2E0A) : const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF8C6D37)
                    : const Color(0xFFFFE082),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.help_outline_rounded,
                  color: isDark
                      ? AndalusianPalette.darkAccentGold
                      : const Color(0xFF8C6D37),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.uncertainBanner!,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? const Color(0xFFFFE082)
                          : const Color(0xFF6D4C41),
                      fontSize: 13,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _controller.dismissUncertainAndSkip(),
                  child: const Text('تخطَّ الكلمة'),
                ),
              ],
            ),
          ),
        if (c.errorMessage != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF3D0C0C) : const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD32F2F)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.mic_off_rounded,
                      color: Color(0xFFD32F2F),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.errorMessage!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFFF8A80)
                              : const Color(0xFFB71C1C),
                          fontSize: 13,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: Icon(
                        c.speechMode.isOnline
                            ? Icons.wifi_rounded
                            : Icons.wifi_off_rounded,
                        size: 18,
                      ),
                      label: Text(
                        c.speechMode.isOnline
                            ? 'إعادة أون لاين'
                            : 'إعادة أوف لاين',
                      ),
                      onPressed: () => _controller.retryVoice(),
                    ),
                    OutlinedButton.icon(
                      icon: Icon(
                        c.speechMode.isOnline
                            ? Icons.wifi_off_rounded
                            : Icons.wifi_rounded,
                        size: 18,
                      ),
                      label: Text(
                        c.speechMode.isOnline
                            ? 'تسميع أوف لاين'
                            : 'تسميع أون لاين',
                      ),
                      onPressed: () => _controller.retryVoice(
                        mode: c.speechMode.isOnline
                            ? TasmeeSpeechMode.offlineOnly
                            : TasmeeSpeechMode.onlineOnly,
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.quiz_rounded, size: 18),
                      label: const Text('نمط مسبار'),
                      onPressed: () => _controller.switchToMisbar(),
                    ),
                    if (c.lastVoiceFailure ==
                            TasmeeStartFailure.offlinePackMissing ||
                        c.lastVoiceFailure == TasmeeStartFailure.dualModeFailed)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('تنزيل الحزمة العربية'),
                        onPressed: () => _controller.openPackDownload(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        // لافتة التحويل الفوري إلى مسبار (ليست شاشة خطأ):
        // تسمّي سبب تعذّر الصوت دون نت، وتؤكد استمرار الجلسة
        // باللمس، وتقدم الخيارات اللاحقة: تجربة الصوت أونلاين،
        // أو تنزيل الحزمة العربية، أو إعادة المحاولة صوتياً.
        if (c.useMisbar && c.masbarNotice != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0B3D2E) : const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2E7D32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.quiz_rounded,
                      color: Color(0xFF2E7D32),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.masbarNotice!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFA5D6A7)
                              : const Color(0xFF1B5E20),
                          fontSize: 13,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.wifi_off_rounded, size: 18),
                      label: const Text('تسميع أوف لاين'),
                      onPressed: () => _controller.tryOfflineVoice(),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.wifi_rounded, size: 18),
                      label: const Text('تسميع أون لاين'),
                      onPressed: () => _controller.tryOnlineVoice(),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('تنزيل الحزمة العربية'),
                      onPressed: () => _controller.openPackDownload(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              Icon(
                c.audioRecordingActive
                    ? Icons.fiber_manual_record_rounded
                    : Icons.mic_off_rounded,
                size: 14,
                color: c.audioRecordingActive
                    ? const Color(0xFFD32F2F)
                    : AndalusianPalette.textSecondary(isDark),
              ),
              const SizedBox(width: 4),
              Text(
                c.audioRecordingActive
                    ? 'يُسجَّل صوتياً الآن — يُحفظ على جهازك فقط لمراجعة أخطائك.'
                    : 'التسجيل الصوتي غير متاح في هذه الجلسة — ستُسجَّل الأخطاء نصاً فقط.',
                style: TextStyle(
                  fontSize: 11,
                  color: AndalusianPalette.textSecondary(isDark),
                ),
              ),
            ],
          ),
        ),
        if (c.listeningOnDevice != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: [
                Icon(
                  c.listeningOnDevice!
                      ? Icons.devices_rounded
                      : Icons.wifi_rounded,
                  size: 14,
                  color: AndalusianPalette.textSecondary(isDark),
                ),
                const SizedBox(width: 4),
                Text(
                  c.listeningOnDevice!
                      ? 'وضع التسميع: أوف لاين'
                      : 'وضع التسميع: أونلاين',
                  style: TextStyle(
                    fontSize: 11,
                    color: AndalusianPalette.textSecondary(isDark),
                  ),
                ),
              ],
            ),
          ),
        _buildListeningPanel(isDark),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _buildWordsArea(),
          ),
        ),
        _buildControlBar(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            'دقة التسميع أوف لاين تعتمد على جهازك وحزمة العربية. '
            'ملاحظات النطق والتجويد آلية وتقديرية وقد تخطئ، '
            'ولا تغني عن القراءة على معلّم متقن. '
            'تحليل التجويد بداية تدريجية: قواعد نصية وزمنية '
            'بسيطة فقط (طول المد والغنة تقديرياً)، وليس تحليلاً '
            'صوتياً كاملاً.',
            style: TextStyle(
              fontSize: 11,
              color: AndalusianPalette.textSecondary(isDark),
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  /// لوحة الاستماع الحي: حالة «يستمع»، عدّاد الميكروفون،
  /// النص الحي، وتنبيه صمت الميكروفون — حتى يرى المستخدم
  /// أن التطبيق يسمعه فعلاً، ولا يبقى أي فشل صامتاً.
  Widget _buildListeningPanel(bool isDark) {
    final c = _controller;
    final listening = c.listeningState == TasmeeListenerState.listening;
    final starting =
        c.listeningState == TasmeeListenerState.starting ||
        c.listeningState == TasmeeListenerState.restarting;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: listening
              ? (isDark ? const Color(0xFF0B3D2E) : const Color(0xFFE8F5E9))
              : (isDark
                    ? AndalusianPalette.darkModal
                    : const Color(0xFFF5F5F5)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  listening
                      ? Icons.mic_rounded
                      : (starting
                            ? Icons.hourglass_top_rounded
                            : Icons.mic_off_rounded),
                  size: 18,
                  color: listening
                      ? const Color(0xFF2E7D32)
                      : AndalusianPalette.textSecondary(isDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    listening
                        ? 'يستمع الآن — تكلّم وستظهر كلماتك هنا'
                        : (starting
                              ? 'جارٍ بدء الاستماع…'
                              : (c.voiceEnabled
                                    ? 'الاستماع متوقف مؤقتاً'
                                    : 'التسميع الصوتي متوقف — اضغط زر الميكروفون')),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: listening
                          ? const Color(0xFF2E7D32)
                          : AndalusianPalette.textSecondary(isDark),
                    ),
                  ),
                ),
                if (listening)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (listening) ...[
              const SizedBox(height: 6),
              StreamBuilder<double>(
                stream: c.soundLevels,
                initialData: 0,
                builder: (context, snapshot) {
                  final raw = snapshot.data ?? 0;
                  // مستويات speech_to_text على أندرويد تقريبية؛
                  // نعرضها مقياساً نسبياً 0..1.
                  final level = (raw.clamp(0, 10)) / 10;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: level,
                      minHeight: 6,
                      backgroundColor: isDark
                          ? AndalusianPalette.darkBorder
                          : Colors.grey[300],
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF2E7D32),
                      ),
                    ),
                  );
                },
              ),
            ],
            if (c.liveTranscript.isNotEmpty && c.voiceEnabled)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'تسمع الآن: "${c.liveTranscript}"',
                  style: TextStyle(
                    fontSize: 12,
                    color: AndalusianPalette.textSecondary(isDark),
                    fontFamily: 'Uthmani',
                  ),
                ),
              ),
            if (c.micSilent && listening)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'الميكروفون لا يلتقط صوتاً — تكلّم بصوت أعلى وأقرب إلى الميكروفون، وتأكد أن لا تطبيق آخر يستخدمه.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFFFE082)
                        : const Color(0xFF8C6D37),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWordsArea() {
    final c = _controller;
    if (c.useMisbar && c.misbarQuestion != null) {
      return _buildMisbarCard();
    }
    final widgets = <Widget>[];
    var tokenIndex = 0;
    for (final ayah in c.ayahs) {
      final ayahTokens = <Widget>[];
      while (tokenIndex < c.tokens.length &&
          c.tokens[tokenIndex].ayah.number == ayah.number) {
        ayahTokens.add(_buildWordChip(tokenIndex));
        tokenIndex++;
      }
      final isDark = Theme.of(context).brightness == Brightness.dark;
      widgets.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AndalusianPalette.card(isDark),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? AndalusianPalette.darkBorder
                  : const Color(0xFFE5D4A3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(spacing: 8, runSpacing: 10, children: ayahTokens),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  ayahEndMarker(ayah.numberInSurah),
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? AndalusianPalette.darkAccentGold
                        : const Color(0xFF8C6D37),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widgets,
    );
  }

  Widget _buildWordChip(int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = _controller;
    final token = c.tokens[index];
    final revealed = index < c.currentIndex || c.manualRevealed.contains(index);
    // الكلمات التي سُمعت حياً في النتيجة الجزئية الحالية
    // (لم تُثبَّت بعد): تُظلل ذهبياً ليرى المستخدم المتابعة.
    final liveHeard =
        !revealed &&
        index >= c.currentIndex &&
        index < c.currentIndex + c.liveMatchedCount;
    final isCurrent = index == c.currentIndex && !liveHeard;
    final isMistake = c.mistakeIndices.contains(index);
    final isHinted = c.hintedIndex == index;

    Color textColor = AndalusianPalette.textPrimary(isDark);
    Color bgColor = Colors.transparent;
    BoxBorder? border;
    if (isMistake && revealed) {
      textColor = const Color(0xFFB71C1C);
      bgColor = const Color(0xFFFFEBEE);
    } else if (revealed) {
      textColor = AndalusianPalette.heading(isDark);
    }
    if (liveHeard) {
      bgColor = isDark ? const Color(0xFF3A2E0A) : const Color(0xFFFFF3C4);
      textColor = AndalusianPalette.heading(isDark);
    }
    if (isCurrent) {
      border = Border.all(color: const Color(0xFFC5A059), width: 1.5);
      bgColor = isDark ? AndalusianPalette.darkModal : const Color(0xFFFFF8E1);
    }
    if (isHinted) {
      bgColor = isDark ? AndalusianPalette.darkModal : const Color(0xFFFFF3E0);
    }

    return GestureDetector(
      onTap: () {
        if (!revealed && index == c.currentIndex) {
          _controller.revealCurrent();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: border,
        ),
        child: Text(
          revealed || liveHeard ? token.rawWord : '…',
          style: TextStyle(
            fontFamily: 'Uthmani',
            fontSize: 22,
            height: 1.6,
            fontWeight: isCurrent || liveHeard
                ? FontWeight.bold
                : FontWeight.w600,
            color: revealed || liveHeard
                ? textColor
                : AndalusianPalette.textSecondary(
                    isDark,
                  ).withAlpha(isDark ? 120 : 90),
          ),
        ),
      ),
    );
  }

  Widget _buildMisbarCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final question = _controller.misbarQuestion!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AndalusianPalette.card(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? AndalusianPalette.darkBorder
              : const Color(0xFFE5D4A3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'نمط مسبار: اختر الكلمة التالية',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AndalusianPalette.heading(isDark),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'التعرف الصوتي غير متاح حالياً. أكمل التسميع باختيار الكلمة الصحيحة — كل إجابة خاطئة تُسجل في «أخطائي» — أو اضغط «كشف» في الأسفل لكشف الكلمة والتقدم يدوياً.',
            style: TextStyle(
              fontSize: 12,
              color: AndalusianPalette.textSecondary(isDark),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          if (question.contextBefore.isNotEmpty)
            Text(
              question.contextBefore,
              style: TextStyle(
                fontFamily: 'Uthmani',
                fontSize: 20,
                color: AndalusianPalette.textPrimary(isDark),
              ),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          for (var i = 0; i < question.options.length; i++) ...[
            _buildMisbarOption(i, question.options[i]),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildMisbarOption(int index, MisbarOptionItem option) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color borderColor = isDark
        ? AndalusianPalette.darkBorder
        : const Color(0xFFE5D4A3);
    Color bgColor = AndalusianPalette.card(isDark);
    if (_controller.selectedMisbarOptionIndex != null) {
      if (option.isCorrect) {
        borderColor = const Color(0xFF2E7D32);
        bgColor = const Color(0xFFE8F5E9);
      } else if (index == _controller.selectedMisbarOptionIndex) {
        borderColor = const Color(0xFFD32F2F);
        bgColor = const Color(0xFFFFEBEE);
      }
    }
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor, width: 1.2),
      ),
      color: bgColor,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _controller.selectedMisbarOptionIndex != null
            ? null
            : () => _controller.answerMisbar(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Text(
            option.word,
            style: TextStyle(
              fontFamily: 'Uthmani',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AndalusianPalette.textPrimary(isDark),
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _buildControlBar() {
    final c = _controller;
    Widget modeButton(TasmeeSpeechMode mode) {
      final online = mode.isOnline;
      final active = c.voiceEnabled && c.speechMode == mode;
      return Expanded(
        child: ElevatedButton.icon(
          icon: Icon(
            active
                ? Icons.stop_rounded
                : online
                ? Icons.wifi_rounded
                : Icons.wifi_off_rounded,
            size: 19,
          ),
          label: Text(
            active
                ? online
                      ? 'إيقاف أون لاين'
                      : 'إيقاف أوف لاين'
                : online
                ? 'تسميع أون لاين'
                : 'تسميع أوف لاين',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: active
                ? const Color(0xFFD32F2F)
                : online
                ? const Color(0xFF1565C0)
                : const Color(0xFF0B3D2E),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => _controller.toggleVoice(mode: mode),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              modeButton(TasmeeSpeechMode.offlineOnly),
              const SizedBox(width: 10),
              modeButton(TasmeeSpeechMode.onlineOnly),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
                  label: const Text('تلميح'),
                  onPressed: _showHint,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.visibility_rounded, size: 18),
                  label: const Text('كشف'),
                  onPressed: () => _controller.revealCurrent(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final c = _controller;
    final total = c.totalWords;
    final manual = c.manualRevealed.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF0B3D2E),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFFC5A059),
                  size: 48,
                ),
                const SizedBox(height: 10),
                const Text(
                  'ما شاء الله! أتممت التسميع',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'صحيحة: ${toArabicDigits(c.correctCount)} · متخطاة: ${toArabicDigits(c.skippedCount)} · مبدّلة: ${toArabicDigits(c.substitutedCount)} · كُشفت يدوياً: ${toArabicDigits(manual)} · من أصل ${toArabicDigits(total)} كلمة',
                  style: const TextStyle(color: Color(0xFFECE4D1)),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (c.sessionMistakes.isNotEmpty) ...[
            const Text(
              'أخطاء هذه الجلسة (سُجلت في «أخطائي» للمراجعة):',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            for (final result in c.sessionMistakes)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFFE5D4A3)),
                ),
                child: ListTile(
                  title: Text(
                    '${result.token.rawWord} — ${result.errorType?.label ?? ''}',
                    style: const TextStyle(fontFamily: 'Uthmani', fontSize: 17),
                  ),
                  subtitle: Text(
                    result.spokenWord != null && result.spokenWord!.isNotEmpty
                        ? 'قيل: "${result.spokenWord}" · سورة ${toArabicDigits(result.token.surahNumber)} · الآية ${toArabicDigits(result.token.ayahNumber)}'
                        : 'سورة ${toArabicDigits(result.token.surahNumber)} · الآية ${toArabicDigits(result.token.ayahNumber)}',
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ] else
            const Text(
              'ما شاء الله! لا أخطاء في هذه الجلسة.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.format_list_bulleted_rounded),
            label: const Text('عرض سجل «أخطائي»'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: const Color(0xFFECE4D1),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => context.push('/hifz/mistakes'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.wifi_off_rounded),
                  label: const Text('إعادة أوف لاين'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3D2E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _controller.restartSession(
                    mode: TasmeeSpeechMode.offlineOnly,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.wifi_rounded),
                  label: const Text('إعادة أون لاين'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1565C0),
                    side: const BorderSide(color: Color(0xFF1565C0)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _controller.restartSession(
                    mode: TasmeeSpeechMode.onlineOnly,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
