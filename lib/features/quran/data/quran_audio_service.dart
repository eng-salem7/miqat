import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../../../core/services/audio_download_service.dart';
import '../domain/quran_models.dart';
import '../domain/quran_text.dart';

/// Comprehensive Audio Service for Quran Recitation with Smart Playback & Dio Downloading.
///
/// مصدر التلاوة الوحيد في التطبيق هو الشيخ مشاري راشد العفاسي:
/// الآيات من EveryAyah (Alafasy_128kbps)، والسور الكاملة من
/// Mp3Quran (afs)، والبديل عند التعذّر من AlQuranCloud
/// (ar.alafasy) — كلها تلاوة العفاسي نفسها، وكل وسوم الصوت
/// (MediaItem) تحمل اسمه عبر [reciterName].
class QuranAudioService {
  QuranAudioService._();
  static final QuranAudioService instance = QuranAudioService._();

  /// اسم القارئ الوحيد في التطبيق — يُستخدم في كل وسوم الصوت.
  static const String reciterName = 'مشاري راشد العفاسي';

  static const String everyAyahBaseUrl =
      'https://everyayah.com/data/Alafasy_128kbps/';
  static const String mp3QuranBaseUrl =
      'https://server8.mp3quran.net/afs/';
  static const String alQuranCloudBaseUrl =
      'https://cdn.islamic.network/quran/audio/128/ar.alafasy/';

  // Surah 1 (Al-Fatiha) ayahs pre-bundled in assets
  static final Set<int> _bundledAlFatihaAyahs = {1, 2, 3, 4, 5, 6, 7};

  /// تقدير تقريبي لحجم المصحف الصوتي كاملاً (تلاوة العفاسي 128kbps،
  /// نحو 23 ساعة): ~1.2 غيغابايت. يُعرض في الواجهة قبل التحميل
  /// المجمّع لينتبه المستخدم للمساحة والبيانات؛ الحجم الفعلي يختلف
  /// قليلاً حسب السور.
  static const double estimatedFullQuranSizeMB = 1250;

  /// تقدير تقريبي لحجم سورة واحدة (~11MB وسطياً على 114 سورة).
  static const double estimatedSurahSizeMB =
      estimatedFullQuranSizeMB / 114;

  /// Returns 6-digit key: 3 digits for surah + 3 digits for ayah (e.g. 001001)
  static String formatAyahKey(int surahNumber, int ayahNumberInSurah) {
    final s = surahNumber.toString().padLeft(3, '0');
    final a = ayahNumberInSurah.toString().padLeft(3, '0');
    return '$s$a';
  }

  /// Formats 3-digit Surah key (e.g. 001)
  static String formatSurahKey(int surahNumber) {
    return surahNumber.toString().padLeft(3, '0');
  }

  /// Constructs the CORS-friendly EveryAyah streaming URL.
  static String getEveryAyahUrl(int surahNumber, int ayahNumberInSurah) {
    return '$everyAyahBaseUrl${formatAyahKey(surahNumber, ayahNumberInSurah)}.mp3';
  }

  /// Constructs the Surah-level MP3 streaming URL from Mp3Quran.
  static String getSurahAudioUrl(int surahNumber) {
    return '$mp3QuranBaseUrl${formatSurahKey(surahNumber)}.mp3';
  }

  /// رابط بديل لسورة كاملة من AlQuranCloud (نفس تلاوة العفاسي،
  /// ar.alafasy): يُستخدم تلقائياً عند تعذّر المصدر الأساسي
  /// (Mp3Quran) في التنزيل.
  static String getSurahAudioFallbackUrl(int surahNumber) {
    return 'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$surahNumber.mp3';
  }

  /// رابط آية من AlQuranCloud (تلاوة العفاسي ar.alafasy) برقم
  /// الآية العام في المصحف (1–6236): بديل عند تعذّر مصدر
  /// EveryAyah في التنزيل.
  static String getAlQuranCloudAyahUrl(int globalAyahNumber) {
    return '$alQuranCloudBaseUrl$globalAyahNumber.mp3';
  }

  /// Checks if an Ayah is available offline (bundled or downloaded).
  Future<bool> isAyahOffline(Ayah ayah) async {
    if (ayah.surahNumber == 1 && _bundledAlFatihaAyahs.contains(ayah.numberInSurah)) {
      return true;
    }
    final fileName = '${formatAyahKey(ayah.surahNumber, ayah.numberInSurah)}.mp3';
    return AudioDownloadService.instance.isDownloaded('ayahs', fileName);
  }

  /// Checks if all ayahs on a page are available offline.
  Future<bool> isPageOffline(List<Ayah> ayahs) async {
    if (ayahs.isEmpty) return false;
    for (final ayah in ayahs) {
      if (!await isAyahOffline(ayah)) {
        return false;
      }
    }
    return true;
  }

  /// Checks if a complete Surah MP3 is downloaded locally.
  Future<bool> isSurahDownloaded(int surahNumber) async {
    if (surahNumber == 1) return true; // Pre-bundled in assets
    final fileName = '${formatSurahKey(surahNumber)}.mp3';
    return AudioDownloadService.instance.isDownloaded('surahs', fileName);
  }

  /// Returns the set of all downloaded Surah numbers (including pre-bundled Surah 1).
  Future<Set<int>> getDownloadedSurahs() async {
    final downloaded = <int>{};
    for (var i = 1; i <= 114; i++) {
      if (await isSurahDownloaded(i)) {
        downloaded.add(i);
      }
    }
    return downloaded;
  }

  /// Smart AudioSource for an Ayah:
  /// 1. Bundled asset (Al-Fatiha) -> instant offline playback.
  /// 2. Locally downloaded file (via Dio & path_provider) -> offline playback.
  /// 3. Online stream (EveryAyah CDN with CORS) -> fallback.
  Future<AudioSource> resolveAyahAudioSource(Ayah ayah) async {
    final key = formatAyahKey(ayah.surahNumber, ayah.numberInSurah);
    final mediaItem = MediaItem(
      id: 'ayah_${ayah.number}',
      title: 'آية ${toArabicDigits(ayah.numberInSurah)}',
      artist: reciterName,
      album: 'القرآن الكريم',
    );

    // 1. Asset check
    if (ayah.surahNumber == 1 && _bundledAlFatihaAyahs.contains(ayah.numberInSurah)) {
      return AudioSource.asset(
        'assets/audio/$key.mp3',
        tag: mediaItem,
      );
    }

    // 2. Smart resolver (Local file or network)
    final remoteUrl = getEveryAyahUrl(ayah.surahNumber, ayah.numberInSurah);
    return AudioDownloadService.instance.resolveSmartAudioSource(
      remoteUrl: remoteUrl,
      category: 'ayahs',
      fileName: '$key.mp3',
      mediaId: 'ayah_${ayah.number}',
      title: 'آية ${toArabicDigits(ayah.numberInSurah)}',
      artist: reciterName,
      customTag: mediaItem,
    );
  }

  /// Smart AudioSource for a complete Surah:
  /// 1. If local file exists, plays offline from local storage.
  /// 2. Otherwise streams from Mp3Quran servers.
  Future<AudioSource> resolveSurahAudioSource(int surahNumber, {String? surahName}) async {
    final key = formatSurahKey(surahNumber);
    final remoteUrl = getSurahAudioUrl(surahNumber);
    final displayName = surahName ?? 'سورة $surahNumber';

    if (surahNumber == 1) {
      // ignore: deprecated_member_use
      return ConcatenatingAudioSource(
        children: [1, 2, 3, 4, 5, 6, 7]
            .map((a) => AudioSource.asset(
                  'assets/audio/00100$a.mp3',
                  tag: MediaItem(
                    id: 'surah_1_ayah_$a',
                    title: 'سورة الفاتحة - آية $a',
                    artist: reciterName,
                    album: 'سورة الفاتحة',
                  ),
                ))
            .toList(),
      );
    }

    return AudioDownloadService.instance.resolveSmartAudioSource(
      remoteUrl: remoteUrl,
      category: 'surahs',
      fileName: '$key.mp3',
      mediaId: 'surah_$surahNumber',
      title: displayName,
      artist: reciterName,
      customTag: MediaItem(
        id: 'surah_$surahNumber',
        title: displayName,
        artist: reciterName,
        album: 'القرآن الكريم',
      ),
    );
  }

  /// Checks if all ayahs of a whole Surah (per-ayah files) are
  /// available offline. This is what the Quran page download button
  /// checks: the button downloads the complete Surah, so it is
  /// "downloaded" only when every ayah of the Surah is on the device.
  Future<bool> isSurahAyahsOffline(List<Ayah> surahAyahs) async {
    return isPageOffline(surahAyahs);
  }

  /// Downloads all Ayahs of a given page using [Dio].
  Future<void> downloadPage(
    List<Ayah> ayahs, {
    required void Function(double progress, String status) onProgress,
  }) async {
    if (kIsWeb || ayahs.isEmpty) return;

    for (var i = 0; i < ayahs.length; i++) {
      final ayah = ayahs[i];
      final key = formatAyahKey(ayah.surahNumber, ayah.numberInSurah);
      final fileName = '$key.mp3';

      final exists = await AudioDownloadService.instance.isDownloaded('ayahs', fileName);
      if (exists) {
        onProgress((i + 1) / ayahs.length, 'آية ${toArabicDigits(ayah.numberInSurah)} جاهزة محلياً');
        continue;
      }

      onProgress(i / ayahs.length, 'جاري تنزيل الآية ${toArabicDigits(ayah.numberInSurah)}...');
      final url = getEveryAyahUrl(ayah.surahNumber, ayah.numberInSurah);

      // المصدر الأساسي EveryAyah (العفاسي)؛ عند تعذّره يُجرَّب
      // تلقائياً بديل AlQuranCloud (العفاسي أيضاً) برقم الآية العام.
      try {
        await AudioDownloadService.instance.downloadAudio(
          url: url,
          category: 'ayahs',
          fileName: fileName,
          onProgress: (p) {
            final totalProgress = (i + p) / ayahs.length;
            onProgress(totalProgress, 'جاري تنزيل الآية ${toArabicDigits(ayah.numberInSurah)} (${toArabicDigits((p * 100).toInt())}٪)');
          },
        );
      } catch (_) {
        await AudioDownloadService.instance.downloadAudio(
          url: getAlQuranCloudAyahUrl(ayah.number),
          category: 'ayahs',
          fileName: fileName,
          onProgress: (p) {
            final totalProgress = (i + p) / ayahs.length;
            onProgress(totalProgress, 'جاري تنزيل الآية ${toArabicDigits(ayah.numberInSurah)} (${toArabicDigits((p * 100).toInt())}٪)');
          },
        );
      }

      onProgress((i + 1) / ayahs.length, 'تم تنزيل الآية ${toArabicDigits(ayah.numberInSurah)}');
    }
  }

  /// Downloads **all ayahs of a whole Surah** (per-ayah audio files,
  /// same storage as [downloadPage]) so the Surah can be listened to
  /// offline from any of its pages. This is what the Quran page
  /// download button uses: pressing it downloads the complete Surah
  /// of the current page, from its first ayah to its last, not just
  /// the page the user is on.
  ///
  /// Progress reported via [onProgress] is over the whole Surah
  /// (0.0–1.0) with a status line such as "آية ٥ من ٢٨٦".
  /// Ayahs already downloaded are skipped (reported as ready) and
  /// are never re-downloaded, so a partially downloaded Surah is
  /// simply completed.
  Future<void> downloadSurahAyahs(
    List<Ayah> surahAyahs, {
    required void Function(double progress, String status) onProgress,
  }) async {
    if (kIsWeb || surahAyahs.isEmpty) return;

    for (var i = 0; i < surahAyahs.length; i++) {
      final ayah = surahAyahs[i];
      final key = formatAyahKey(ayah.surahNumber, ayah.numberInSurah);
      final fileName = '$key.mp3';
      final position =
          'آية ${toArabicDigits(ayah.numberInSurah)} من ${toArabicDigits(surahAyahs.length)}';

      final exists = await AudioDownloadService.instance.isDownloaded('ayahs', fileName);
      if (exists) {
        onProgress((i + 1) / surahAyahs.length, '$position جاهزة محلياً');
        continue;
      }

      onProgress(i / surahAyahs.length, 'جاري تنزيل $position...');
      final url = getEveryAyahUrl(ayah.surahNumber, ayah.numberInSurah);

      // المصدر الأساسي EveryAyah (العفاسي)؛ عند تعذّره يُجرَّب
      // تلقائياً بديل AlQuranCloud (العفاسي أيضاً) برقم الآية العام.
      try {
        await AudioDownloadService.instance.downloadAudio(
          url: url,
          category: 'ayahs',
          fileName: fileName,
          onProgress: (p) {
            final totalProgress = (i + p) / surahAyahs.length;
            onProgress(totalProgress, 'جاري تنزيل $position (${toArabicDigits((p * 100).toInt())}٪)');
          },
        );
      } catch (_) {
        await AudioDownloadService.instance.downloadAudio(
          url: getAlQuranCloudAyahUrl(ayah.number),
          category: 'ayahs',
          fileName: fileName,
          onProgress: (p) {
            final totalProgress = (i + p) / surahAyahs.length;
            onProgress(totalProgress, 'جاري تنزيل $position (${toArabicDigits((p * 100).toInt())}٪)');
          },
        );
      }

      onProgress((i + 1) / surahAyahs.length, 'تم تنزيل $position');
    }
  }

  /// Downloads a complete Surah MP3 file using [Dio].
  /// [cancelToken] يمرَّر إلى Dio ليمكن إلغاء التحميل من الواجهة
  /// (التحميل المجمّع).
  /// المصدر الأساسي Mp3Quran (العفاسي)؛ عند تعذّره يُجرَّب
  /// تلقائياً بديل AlQuranCloud (العفاسي أيضاً). إلغاء المستخدم
  /// (CancelToken) لا يجرّب البديل بل يعيد رمي خطأ الإلغاء.
  Future<void> downloadSurah(
    int surahNumber, {
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    final key = formatSurahKey(surahNumber);
    final url = getSurahAudioUrl(surahNumber);

    try {
      await AudioDownloadService.instance.downloadAudio(
        url: url,
        category: 'surahs',
        fileName: '$key.mp3',
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        rethrow;
      }
      debugPrint(
          'Primary surah download failed for $surahNumber, trying AlQuranCloud fallback: $e');
      await AudioDownloadService.instance.downloadAudio(
        url: getSurahAudioFallbackUrl(surahNumber),
        category: 'surahs',
        fileName: '$key.mp3',
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    }
  }

  /// Deletes a downloaded Surah MP3.
  Future<bool> deleteSurah(int surahNumber) async {
    final key = formatSurahKey(surahNumber);
    return AudioDownloadService.instance.deleteAudio('surahs', '$key.mp3');
  }

  /// Calculates total size of downloaded Quran audio files in MB.
  Future<double> calculateDownloadedAudioSizeMB() async {
    return AudioDownloadService.instance.getDownloadedSizeMB();
  }
}
