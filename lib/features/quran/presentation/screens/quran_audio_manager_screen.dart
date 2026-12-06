import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/services/app_audio_service.dart';
import '../../../../core/services/audio_download_service.dart';
import '../../data/quran_audio_service.dart';
import '../../data/quran_tts_service.dart';
import '../../domain/quran_models.dart';
import '../../domain/quran_text.dart';
import '../providers/quran_providers.dart';

/// Screen allowing the user to manage and download Quran recitations
/// for all 114 Surahs for 100% offline playback.
class QuranAudioManagerScreen extends ConsumerStatefulWidget {
  const QuranAudioManagerScreen({super.key});

  @override
  ConsumerState<QuranAudioManagerScreen> createState() =>
      _QuranAudioManagerScreenState();
}

class _QuranAudioManagerScreenState
    extends ConsumerState<QuranAudioManagerScreen> {
  final QuranAudioService _audioService = QuranAudioService.instance;
  late final AudioPlayer _player;
  StreamSubscription<PlayerState>? _playerSubscription;

  Set<int> _downloadedSurahs = {};
  final Map<int, double> _downloadProgress = {};
  bool _isLoading = true;
  double _totalSizeMB = 0.0;
  String _searchQuery = '';
  int? _currentlyPlayingSurah;

  bool _isBatchDownloading = false;
  CancelToken? _batchCancelToken;
  int _batchTotal = 0;
  int _batchDone = 0;

  /// التحميل المجمّع على WiFi فقط (افتراضياً مفعّل لتفادي استهلاك
  /// بيانات الجوال؛ يُحفظ في SharedPreferences).
  bool _wifiOnly = true;
  static const String _wifiOnlyKey = 'quran_audio_wifi_only';

  /// السورة التي يُنطقها محرك TTS حالياً (بديل آلي عند غياب التلاوة)،
  /// أو null.
  int? _ttsSurah;
  int _ttsAyahIndex = 0;

  @override
  void initState() {
    super.initState();
    _player = AppAudioService.instance.player;
    _loadState();
    _playerSubscription = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed ||
          state.processingState == ProcessingState.idle) {
        if (mounted && _currentlyPlayingSurah != null) {
          setState(() => _currentlyPlayingSurah = null);
        }
      }
    });
  }

  @override
  void dispose() {
    _playerSubscription?.cancel();
    _batchCancelToken?.cancel();
    if (_currentlyPlayingSurah != null) {
      AppAudioService.instance.stop();
    }
    if (_ttsSurah != null) {
      unawaited(QuranTtsService.instance.stop());
    }
    // Do NOT dispose _player (shared singleton)
    super.dispose();
  }

  Future<void> _loadState() async {
    setState(() => _isLoading = true);
    final downloaded = await _audioService.getDownloadedSurahs();
    final size = await _audioService.calculateDownloadedAudioSizeMB();
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _downloadedSurahs = downloaded;
        _totalSizeMB = size;
        _wifiOnly = prefs.getBool(_wifiOnlyKey) ?? true;
        _isLoading = false;
      });
    }
  }

  Future<void> _setWifiOnly(bool value) async {
    setState(() => _wifiOnly = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wifiOnlyKey, value);
  }

  Future<void> _downloadSingleSurah(
    int surahNumber, {
    CancelToken? cancelToken,
    bool silent = false,
  }) async {
    if (_downloadProgress.containsKey(surahNumber)) return;

    setState(() {
      _downloadProgress[surahNumber] = 0.0;
    });

    try {
      await _audioService.downloadSurah(
        surahNumber,
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _downloadProgress[surahNumber] = progress;
            });
          }
        },
        cancelToken: cancelToken,
      );

      final downloaded = await _audioService.getDownloadedSurahs();
      final size = await _audioService.calculateDownloadedAudioSizeMB();
      if (mounted) {
        setState(() {
          _downloadProgress.remove(surahNumber);
          _downloadedSurahs = downloaded;
          _totalSizeMB = size;
        });
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text('تم تنزيل سورة ${toArabicDigits(surahNumber)} بنجاح للاستماع بدون إنترنت'),
              backgroundColor: const Color(0xFF0B3D2E),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloadProgress.remove(surahNumber);
        });
        if (!silent) {
          final cancelled =
              e is DioException && e.type == DioExceptionType.cancel;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                cancelled ? 'أُلغي تنزيل السورة' : 'تعذر تنزيل السورة: $e',
              ),
              backgroundColor:
                  cancelled ? null : Colors.red[800],
            ),
          );
        }
      }
      // يعيد الخطأ ليوقف التحميل المجمّع عند الإلغاء.
      if (e is DioException && e.type == DioExceptionType.cancel) rethrow;
    }
  }

  Future<void> _deleteSurah(int surahNumber) async {
    await _audioService.deleteSurah(surahNumber);
    final downloaded = await _audioService.getDownloadedSurahs();
    final size = await _audioService.calculateDownloadedAudioSizeMB();
    if (mounted) {
      setState(() {
        _downloadedSurahs = downloaded;
        _totalSizeMB = size;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الملف الصوتي لتوفير المساحة'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// Download batch of surahs (e.g. Mufassal or all surahs).
  /// يفحص الاتصال أولاً، ويحترم خيار «WiFi فقط»، ويقبل الإلغاء.
  Future<void> _startBatchDownload(List<int> surahNumbers) async {
    if (_isBatchDownloading) return;

    // 1) فحص الشبكة قبل تحميل مجمّع كبير.
    final online = await AudioDownloadService.instance.hasNetwork();
    if (!mounted) return;
    if (!online) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يوجد اتصال بالإنترنت الآن — لا يمكن تنزيل التلاوة. '
            'جرّب لاحقاً عند توفر النت.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // 2) خيار WiFi فقط: إن لم يكن الاتصال الحالي WiFi، اسأل قبل
    // استهلاك بيانات الجوال (المصحف كاملاً نحو ١.٢ غيغابايت).
    if (_wifiOnly) {
      final connectivity = await Connectivity().checkConnectivity();
      if (mounted && !connectivity.contains(ConnectivityResult.wifi)) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('لست على WiFi'),
            content: const Text(
              'خيار «التحميل على WiFi فقط» مفعّل، وأنت الآن لست على '
              'شبكة WiFi. تحميل السور قد يستهلك بيانات جوال كبيرة '
              '(المصحف كاملاً نحو ١.٢ غيغابايت).',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('إلغاء'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('تحميل ببيانات الجوال'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }

    final pending =
        surahNumbers.where((n) => !_downloadedSurahs.contains(n)).toList();
    if (pending.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('كل السور المطلوبة محمّلة أصلاً')),
      );
      return;
    }

    final token = CancelToken();
    setState(() {
      _isBatchDownloading = true;
      _batchCancelToken = token;
      _batchTotal = pending.length;
      _batchDone = 0;
    });

    var count = 0;
    var cancelled = false;
    for (final num in pending) {
      if (token.isCancelled) {
        cancelled = true;
        break;
      }
      try {
        await _downloadSingleSurah(num, cancelToken: token, silent: true);
        count++;
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) {
          cancelled = true;
          break;
        }
        // فشل سورة واحدة (شبكة مثلاً) لا يوقف بقية الدفعة.
        debugPrint('Batch download failed for surah $num: $e');
      } catch (e) {
        debugPrint('Batch download failed for surah $num: $e');
      }
      if (mounted) setState(() => _batchDone = count);
    }

    if (mounted) {
      setState(() {
        _isBatchDownloading = false;
        _batchCancelToken = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cancelled
                ? 'أُلغي التحميل المجمّع بعد تنزيل ${toArabicDigits(count)} سورة'
                : 'اكتمل تنزيل ${toArabicDigits(count)} سورة للاستماع بدون نت',
          ),
          backgroundColor: const Color(0xFF0B3D2E),
        ),
      );
    }
  }

  void _cancelBatchDownload() {
    _batchCancelToken?.cancel();
  }

  /// النطق الآلي (TTS) لسورة غير محمّلة: بديل عند غياب التلاوة
  /// والإنترنت. نطق آلي وليس تلاوة — يُوضَّح للمستخدم صراحة.
  Future<void> _playTtsSurah(Surah surah) async {
    if (_ttsSurah == surah.number) {
      await QuranTtsService.instance.stop();
      if (mounted) setState(() => _ttsSurah = null);
      return;
    }
    if (_currentlyPlayingSurah != null) {
      await AppAudioService.instance.stop();
      if (mounted) setState(() => _currentlyPlayingSurah = null);
    }
    final ok = await QuranTtsService.instance.speakSurah(
      surah.ayahs,
      onAyahStarted: (i) {
        if (mounted) setState(() => _ttsAyahIndex = i);
      },
      onDone: () {
        if (mounted) setState(() => _ttsSurah = null);
      },
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _ttsSurah = surah.number;
        _ttsAyahIndex = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'هذا نطق آلي (TTS) وليس تلاوة — للاستماع للتلاوة حمّل '
            'السورة عند توفر الإنترنت.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يتوفر صوت عربي للنطق الآلي في هذا الجهاز. '
            'ثبّت صوتاً عربياً من إعدادات الجهاز أو حمّل التلاوة عند توفر النت.',
          ),
        ),
      );
    }
  }

  Future<void> _playSurahPreview(int surahNumber) async {
    final contextId = 'surah_preview_$surahNumber';
    if (_currentlyPlayingSurah == surahNumber) {
      await AppAudioService.instance.stop();
      setState(() => _currentlyPlayingSurah = null);
      return;
    }
    // أوقف النطق الآلي قبل بدء التلاوة.
    if (_ttsSurah != null) {
      await QuranTtsService.instance.stop();
      if (mounted) setState(() => _ttsSurah = null);
    }

    try {
      final source = await QuranAudioService.instance.resolveSurahAudioSource(surahNumber);
      await AppAudioService.instance.playSource(source, contextId: contextId);
      setState(() => _currentlyPlayingSurah = surahNumber);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر التشغيل: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final quranDataAsync = ref.watch(quranDataProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'التلاوات بدون إنترنت (أوفلاين)',
          style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _loadState,
          ),
          const ThemeToggleButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : quranDataAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('خطأ في تحميل البيانات: $err')),
              data: (data) {
                final surahs = data.surahs.where((s) {
                  if (_searchQuery.isEmpty) return true;
                  return s.name.contains(_searchQuery) ||
                      s.englishName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                      s.number.toString() == _searchQuery;
                }).toList();

                return Column(
                  children: [
                    _buildOverviewCard(data.surahs),
                    _buildSearchBar(),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: surahs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final surah = surahs[index];
                          return _buildSurahRow(surah);
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildOverviewCard(List<Surah> allSurahs) {
    // getDownloadedSurahs تشمل الفاتحة أصلاً (مدمجة)، فلا +1 هنا
    // (كان +1 يعدّها مرتين).
    final downloadedCount = _downloadedSurahs.length;
    final totalSurahs = allSurahs.length;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0B3D2E),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(25),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.offline_pin, color: Color(0xFFC5A059), size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'جاهزية التلاوة بدون نت: ${toArabicDigits(downloadedCount)} من ${toArabicDigits(totalSurahs)} سورة',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Amiri',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Row(
            children: [
              Icon(Icons.record_voice_over_rounded,
                  color: Color(0xFFC5A059), size: 18),
              SizedBox(width: 6),
              Text(
                'التلاوة بصوت مشاري راشد العفاسي',
                style: TextStyle(
                  color: Color(0xFFC5A059),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Amiri',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'المساحة المستخدمة حالياً: ${convertWesternDigits(_totalSizeMB.toStringAsFixed(1))} ميجابايت (سورة الفاتحة مدمجة جاهزة أوفلاين تلقائياً)',
            style: const TextStyle(color: Color(0xFFE0E0E0), fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'تحميل المصحف كاملاً نحو ${convertWesternDigits((QuranAudioService.estimatedFullQuranSizeMB / 1024).toStringAsFixed(1))} غيغابايت (تقدير) — تأكد من المساحة والاتصال قبل التحميل المجمّع. السور غير المحمّلة تحتاج إنترنت للبث، أو النطق الآلي (ليس تلاوة) دون نت.',
            style: const TextStyle(color: Color(0xFFE0E0E0), fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.wifi, color: Color(0xFFC5A059), size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'التحميل المجمّع على WiFi فقط',
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              Switch(
                value: _wifiOnly,
                activeColor: const Color(0xFFC5A059),
                onChanged: _isBatchDownloading ? null : _setWifiOnly,
              ),
            ],
          ),
          if (_isBatchDownloading) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: _batchTotal > 0 ? _batchDone / _batchTotal : null,
                    backgroundColor: Colors.white24,
                    valueColor:
                        const AlwaysStoppedAnimation(Color(0xFFC5A059)),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${toArabicDigits(_batchDone)} من ${toArabicDigits(_batchTotal)} سورة',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                TextButton.icon(
                  onPressed: _cancelBatchDownload,
                  icon: const Icon(Icons.cancel, color: Colors.white, size: 16),
                  label: const Text(
                    'إلغاء',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC5A059),
                  foregroundColor: const Color(0xFF0B3D2E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                icon: const Icon(Icons.download_for_offline, size: 18),
                label: Text(
                  _isBatchDownloading ? 'جاري التحميل...' : 'تحميل المفصل (ق إلى الناس)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                onPressed: _isBatchDownloading
                    ? null
                    : () {
                        // Surahs 50 to 114 (Al-Mufassal - short surahs)
                        final mufassal = List.generate(65, (i) => 50 + i);
                        _startBatchDownload(mufassal);
                      },
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFC5A059)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                icon: const Icon(Icons.cloud_download, size: 18),
                label: const Text(
                  'تحميل المصحف كاملاً (١١٤ سورة)',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _isBatchDownloading
                    ? null
                    : () {
                        final all = List.generate(114, (i) => i + 1);
                        _startBatchDownload(all);
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        decoration: InputDecoration(
          hintText: 'ابحث عن سورة لتحميلها...',
          prefixIcon: const Icon(Icons.search, color: Color(0xFF0B3D2E)),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: const Color(0xFFC5A059).withAlpha(100)),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
        ),
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
      ),
    );
  }

  Widget _buildSurahRow(Surah surah) {
    final isAlFatiha = surah.number == 1;
    final isDownloaded = isAlFatiha || _downloadedSurahs.contains(surah.number);
    final progress = _downloadProgress[surah.number];
    final isDownloading = progress != null;
    final isPlaying = _currentlyPlayingSurah == surah.number;
    final isMakki = surah.revelationType.toLowerCase() == 'meccan';

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDownloaded
              ? const Color(0xFF0B3D2E).withAlpha(60)
              : Colors.grey.withAlpha(50),
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isDownloaded
              ? const Color(0xFF0B3D2E)
              : Colors.grey.withAlpha(50),
          foregroundColor: isDownloaded ? const Color(0xFFC5A059) : Colors.black87,
          child: Text(
            toArabicDigits(surah.number),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ),
        title: Row(
          children: [
            Text(
              surah.name,
              style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              isMakki ? Icons.account_balance : Icons.mosque,
              size: 15,
              color: const Color(0xFFC5A059),
            ),
            const SizedBox(width: 4),
            Text(
              isMakki ? 'مكية' : 'مدنية',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
        subtitle: isDownloading
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: progress > 0 ? progress : null,
                    backgroundColor: Colors.grey[200],
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF0B3D2E)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'جاري التنزيل: ${toArabicDigits((progress * 100).toInt())}٪',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF0B3D2E)),
                  ),
                ],
              )
            : Text(
                isDownloaded
                    ? (isAlFatiha ? 'مدمجة في التطبيق (أوفلاين دائم)' : 'محملة محلياً (جاهزة أوفلاين ✓)')
                    : _ttsSurah == surah.number
                        ? 'يُنطق آلياً الآن — آية ${toArabicDigits(_ttsAyahIndex + 1)} من ${toArabicDigits(surah.ayahs.length)} (نطق آلي وليس تلاوة)'
                        : '${toArabicDigits(surah.ayahs.length)} آية • تلاوة مشاري راشد العفاسي — تحتاج نت للبث، حمّلها للأوفلاين أو استمع بالنطق الآلي',
                style: TextStyle(
                  fontSize: 12,
                  color: isDownloaded ? const Color(0xFF0B3D2E) : Colors.grey[600],
                  fontWeight: isDownloaded ? FontWeight.bold : FontWeight.normal,
                ),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isDownloaded) ...[
              IconButton(
                tooltip: isPlaying ? 'إيقاف' : 'استماع أوفلاين',
                icon: Icon(
                  isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                  color: const Color(0xFF0B3D2E),
                  size: 30,
                ),
                onPressed: () => _playSurahPreview(surah.number),
              ),
              if (!isAlFatiha)
                IconButton(
                  tooltip: 'حذف من الجهاز',
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                  onPressed: () => _deleteSurah(surah.number),
                ),
            ] else if (isDownloading) ...[
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ] else ...[
              // نطق آلي (TTS) دون نت للسور غير المحمّلة — ليس تلاوة.
              IconButton(
                tooltip: _ttsSurah == surah.number
                    ? 'إيقاف النطق الآلي'
                    : 'استمع بالنطق الآلي (ليس تلاوة)',
                icon: Icon(
                  _ttsSurah == surah.number
                      ? Icons.stop_circle
                      : Icons.record_voice_over,
                  color: const Color(0xFF0B3D2E),
                ),
                onPressed: () => _playTtsSurah(surah),
              ),
              IconButton(
                tooltip: 'تنزيل تلاوة مشاري راشد العفاسي للاستماع بدون نت',
                icon: const Icon(Icons.download, color: Color(0xFF0B3D2E)),
                onPressed: () => _downloadSingleSurah(surah.number),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
