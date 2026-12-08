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

  /// عدد آيات كل سورة (1–114) حسب المصحف المدني — جدول ثابت لأن
  /// أعداد الآيات لا تتغير، ويُتحقق منه في الاختبارات مقابل
  /// `assets/data/quran.json`. يُستخدم لربط مخزني الصوت: تنزيل
  /// سورة (من مدير التلاوات أو بطاقة السورة أو التهيئة) يكتب
  /// ملفات الآيات نفسها التي يقرأ منها التشغيل على مستوى الآية،
  /// فلا يعود التنزيل والتشغيل مخزنين منفصلين.
  static const List<int> surahAyahCounts = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99,
    128, 111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60,
    34, 30, 73, 54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35, 38,
    29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13, 14, 11, 11, 18,
    12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, 29,
    19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8,
    11, 11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
  ];

  /// عدد آيات سورة برقمها (1–114).
  static int surahAyahCount(int surahNumber) =>
      surahAyahCounts[surahNumber - 1];

  /// رقم الآية العام في المصحف (1–6236) من رقم السورة ورقم الآية
  /// فيها — يُستخدم لرابط بديل AlQuranCloud عند تنزيل آية برقمها
  /// دون تحميل بيانات المصحف كاملة.
  static int globalAyahNumber(int surahNumber, int ayahNumberInSurah) {
    var offset = 0;
    for (var i = 0; i < surahNumber - 1; i++) {
      offset += surahAyahCounts[i];
    }
    return offset + ayahNumberInSurah;
  }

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

  /// Checks if a single ayah audio file is downloaded (per-ayah
  /// store `ayahs/SSSAAA.mp3` — the unified store every download
  /// path writes to and every ayah playback reads from).
  Future<bool> isAyahFileDownloaded(
    int surahNumber,
    int ayahNumberInSurah,
  ) async {
    final fileName =
        '${formatAyahKey(surahNumber, ayahNumberInSurah)}.mp3';
    return AudioDownloadService.instance.isDownloaded('ayahs', fileName);
  }

  /// Checks if an Ayah is available offline (bundled or downloaded).
  Future<bool> isAyahOffline(Ayah ayah) async {
    if (ayah.surahNumber == 1 && _bundledAlFatihaAyahs.contains(ayah.numberInSurah)) {
      return true;
    }
    return isAyahFileDownloaded(ayah.surahNumber, ayah.numberInSurah);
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

  /// Checks if all per-ayah audio files of a whole Surah are
  /// downloaded (the unified store). Surah 1 is bundled, so it is
  /// always complete.
  Future<bool> areSurahAyahFilesDownloaded(int surahNumber) async {
    if (surahNumber == 1) return true;
    final count = surahAyahCount(surahNumber);
    for (var i = 1; i <= count; i++) {
      if (!await isAyahFileDownloaded(surahNumber, i)) return false;
    }
    return true;
  }

  /// Checks if a complete Surah is available offline, from EITHER
  /// store: a legacy whole-Surah MP3 (`surahs/SSS.mp3`, written by
  /// older versions) OR all of its per-ayah files (`ayahs/` — the
  /// unified store every download path writes to now). This is the
  /// link that was missing: a Surah downloaded from the audio
  /// manager used to report as "not downloaded" on the Quran page
  /// and vice versa, because each side only checked its own store.
  Future<bool> isSurahDownloaded(int surahNumber) async {
    if (surahNumber == 1) return true; // Pre-bundled in assets
    final fileName = '${formatSurahKey(surahNumber)}.mp3';
    if (await AudioDownloadService.instance
        .isDownloaded('surahs', fileName)) {
      return true;
    }
    return areSurahAyahFilesDownloaded(surahNumber);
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

  /// Smart AudioSource for one ayah, addressed by numbers only
  /// (no [Ayah] object needed): local per-ayah file first, online
  /// stream otherwise. This is the single read path for ayah
  /// audio — Surah playback concatenates it, and page playback
  /// uses it per ayah.
  Future<AudioSource> resolveAyahFileAudioSource({
    required int surahNumber,
    required int ayahNumberInSurah,
    required int globalAyahNumber,
  }) async {
    final mediaItem = MediaItem(
      id: 'ayah_$globalAyahNumber',
      title: 'آية ${toArabicDigits(ayahNumberInSurah)}',
      artist: reciterName,
      album: 'القرآن الكريم',
    );
    final remoteUrl = getEveryAyahUrl(surahNumber, ayahNumberInSurah);
    return AudioDownloadService.instance.resolveSmartAudioSource(
      remoteUrl: remoteUrl,
      category: 'ayahs',
      fileName: '${formatAyahKey(surahNumber, ayahNumberInSurah)}.mp3',
      mediaId: 'ayah_$globalAyahNumber',
      title: 'آية ${toArabicDigits(ayahNumberInSurah)}',
      artist: reciterName,
      customTag: mediaItem,
    );
  }

  /// Smart AudioSource for an Ayah:
  /// 1. Bundled asset (Al-Fatiha) -> instant offline playback.
  /// 2. Locally downloaded file (via Dio & path_provider) -> offline playback.
  /// 3. Online stream (EveryAyah CDN with CORS) -> fallback.
  Future<AudioSource> resolveAyahAudioSource(Ayah ayah) async {
    final key = formatAyahKey(ayah.surahNumber, ayah.numberInSurah);

    // 1. Asset check
    if (ayah.surahNumber == 1 && _bundledAlFatihaAyahs.contains(ayah.numberInSurah)) {
      return AudioSource.asset(
        'assets/audio/$key.mp3',
        tag: MediaItem(
          id: 'ayah_${ayah.number}',
          title: 'آية ${toArabicDigits(ayah.numberInSurah)}',
          artist: reciterName,
          album: 'القرآن الكريم',
        ),
      );
    }

    // 2. Smart resolver (Local file or network)
    return resolveAyahFileAudioSource(
      surahNumber: ayah.surahNumber,
      ayahNumberInSurah: ayah.numberInSurah,
      globalAyahNumber: ayah.number,
    );
  }

  /// Plans offline ayah playback from [startIndex] into [ayahs]:
  /// the consecutive downloaded ayahs starting there, stopping
  /// before the first ayah that is not downloaded. The player can
  /// only continue offline while files exist, so the plan tells
  /// the screen exactly where playback will stop and which ayah
  /// to offer for download.
  Future<OfflineAyahPlaybackPlan> planOfflineAyahPlayback(
    List<Ayah> ayahs,
    int startIndex,
  ) async {
    final playable = <Ayah>[];
    Ayah? firstMissing;
    for (var i = startIndex; i < ayahs.length; i++) {
      if (await isAyahOffline(ayahs[i])) {
        playable.add(ayahs[i]);
      } else {
        firstMissing = ayahs[i];
        break;
      }
    }
    return OfflineAyahPlaybackPlan(
      playable: playable,
      firstMissingAyah: firstMissing,
    );
  }

  /// Smart AudioSource for a complete Surah:
  /// 1. Legacy whole-Surah MP3 downloaded by older versions, if present.
  /// 2. Otherwise the unified per-ayah store: all ayah files
  ///    concatenated, so a Surah downloaded from the Quran page
  ///    also plays whole from the audio manager.
  /// 3. Otherwise streams the whole Surah from Mp3Quran servers.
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

    final wholeMp3Path = await AudioDownloadService.instance
        .getLocalFilePath('surahs', '$key.mp3');
    if (wholeMp3Path != null) {
      return AudioSource.file(
        wholeMp3Path,
        tag: MediaItem(
          id: 'surah_$surahNumber',
          title: displayName,
          artist: reciterName,
          album: 'القرآن الكريم',
        ),
      );
    }

    if (await areSurahAyahFilesDownloaded(surahNumber)) {
      final children = <AudioSource>[];
      for (var i = 1; i <= surahAyahCount(surahNumber); i++) {
        children.add(
          await resolveAyahFileAudioSource(
            surahNumber: surahNumber,
            ayahNumberInSurah: i,
            globalAyahNumber: globalAyahNumber(surahNumber, i),
          ),
        );
      }
      // ignore: deprecated_member_use
      return ConcatenatingAudioSource(children: children);
    }

    return AudioSource.uri(
      Uri.parse(remoteUrl),
      tag: MediaItem(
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
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb || ayahs.isEmpty) return;

    for (var i = 0; i < ayahs.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(
            path: getEveryAyahUrl(ayahs[i].surahNumber, ayahs[i].numberInSurah),
          ),
          type: DioExceptionType.cancel,
        );
      }
      final ayah = ayahs[i];

      final exists = await isAyahFileDownloaded(
        ayah.surahNumber,
        ayah.numberInSurah,
      );
      if (exists) {
        onProgress((i + 1) / ayahs.length, 'آية ${toArabicDigits(ayah.numberInSurah)} جاهزة محلياً');
        continue;
      }

      onProgress(i / ayahs.length, 'جاري تنزيل الآية ${toArabicDigits(ayah.numberInSurah)}...');
      await _downloadAyahFile(
        surahNumber: ayah.surahNumber,
        ayahNumberInSurah: ayah.numberInSurah,
        globalAyahNumber: ayah.number,
        onProgress: (p) {
          final totalProgress = (i + p) / ayahs.length;
          onProgress(totalProgress, 'جاري تنزيل الآية ${toArabicDigits(ayah.numberInSurah)} (${toArabicDigits((p * 100).toInt())}٪)');
        },
        cancelToken: cancelToken,
      );

      onProgress((i + 1) / ayahs.length, 'تم تنزيل الآية ${toArabicDigits(ayah.numberInSurah)}');
    }
  }

  /// Downloads one ayah audio file into the unified per-ayah store
  /// (`ayahs/SSSAAA.mp3`).
  ///
  /// المصدر الأساسي EveryAyah (العفاسي)؛ عند تعذّره يُجرَّب
  /// تلقائياً بديل AlQuranCloud (العفاسي أيضاً) برقم الآية العام.
  /// إلغاء المستخدم (CancelToken) لا يجرّب البديل بل يعيد رمي
  /// خطأ الإلغاء.
  Future<void> _downloadAyahFile({
    required int surahNumber,
    required int ayahNumberInSurah,
    required int globalAyahNumber,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    final key = formatAyahKey(surahNumber, ayahNumberInSurah);
    final fileName = '$key.mp3';
    final url = getEveryAyahUrl(surahNumber, ayahNumberInSurah);

    try {
      await AudioDownloadService.instance.downloadAudio(
        url: url,
        category: 'ayahs',
        fileName: fileName,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        rethrow;
      }
      await AudioDownloadService.instance.downloadAudio(
        url: getAlQuranCloudAyahUrl(globalAyahNumber),
        category: 'ayahs',
        fileName: fileName,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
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
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb || surahAyahs.isEmpty) return;

    for (var i = 0; i < surahAyahs.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(
            path: getEveryAyahUrl(
              surahAyahs[i].surahNumber,
              surahAyahs[i].numberInSurah,
            ),
          ),
          type: DioExceptionType.cancel,
        );
      }
      final ayah = surahAyahs[i];
      final position =
          'آية ${toArabicDigits(ayah.numberInSurah)} من ${toArabicDigits(surahAyahs.length)}';

      final exists = await isAyahFileDownloaded(
        ayah.surahNumber,
        ayah.numberInSurah,
      );
      if (exists) {
        onProgress((i + 1) / surahAyahs.length, '$position جاهزة محلياً');
        continue;
      }

      onProgress(i / surahAyahs.length, 'جاري تنزيل $position...');
      await _downloadAyahFile(
        surahNumber: ayah.surahNumber,
        ayahNumberInSurah: ayah.numberInSurah,
        globalAyahNumber: ayah.number,
        onProgress: (p) {
          final totalProgress = (i + p) / surahAyahs.length;
          onProgress(totalProgress, 'جاري تنزيل $position (${toArabicDigits((p * 100).toInt())}٪)');
        },
        cancelToken: cancelToken,
      );

      onProgress((i + 1) / surahAyahs.length, 'تم تنزيل $position');
    }
  }

  /// Downloads a complete Surah into the SAME per-ayah store
  /// (`ayahs/SSSAAA.mp3`) that ayah-level playback reads from.
  /// This is the link the user asked for: a Surah downloaded from
  /// the audio manager, the home card or onboarding now plays
  /// offline from any of its ayahs on the Quran page — pressing
  /// «استماع» on its first ayah plays the downloaded files.
  ///
  /// Ayahs already downloaded are skipped and never re-downloaded,
  /// so a partially downloaded Surah is simply completed.
  /// [cancelToken] يمرَّر إلى Dio ليمكن إلغاء التحميل من الواجهة
  /// (التحميل المجمّع).
  ///
  /// ملاحظة: سابقاً كان هذا يخزّن ملف MP3 واحداً للسورة كاملة في
  /// `surahs/`، لا يستطيع التشغيل على مستوى الآية استخدامه إطلاقاً
  /// — فكانت السورة «محمّلة» في مدير التلاوات و«غير محمّلة» في
  /// صفحة القرآن في آن واحد. ملفات `surahs/` المنزّلة بإصدارات
  /// أقدم ما زالت تُحترم عند القراءة (انظر [isSurahDownloaded]
  /// و[resolveSurahAudioSource])، لكن التنزيل الجديد يكتب
  /// ملفات الآيات فقط.
  Future<void> downloadSurah(
    int surahNumber, {
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (surahNumber == 1) {
      // Al-Fatiha is bundled in assets; nothing to download.
      onProgress(1.0);
      return;
    }
    final count = surahAyahCount(surahNumber);
    for (var i = 1; i <= count; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(
            path: getEveryAyahUrl(surahNumber, i),
          ),
          type: DioExceptionType.cancel,
        );
      }
      if (await isAyahFileDownloaded(surahNumber, i)) {
        onProgress(i / count);
        continue;
      }
      await _downloadAyahFile(
        surahNumber: surahNumber,
        ayahNumberInSurah: i,
        globalAyahNumber: globalAyahNumber(surahNumber, i),
        onProgress: (p) => onProgress((i - 1 + p) / count),
        cancelToken: cancelToken,
      );
      onProgress(i / count);
    }
  }

  /// Deletes a downloaded Surah: its legacy whole-Surah MP3 (if
  /// any) and all of its per-ayah files, so the download state
  /// stays consistent in both stores.
  Future<bool> deleteSurah(int surahNumber) async {
    var deletedAny = false;
    final key = formatSurahKey(surahNumber);
    if (await AudioDownloadService.instance
        .deleteAudio('surahs', '$key.mp3')) {
      deletedAny = true;
    }
    if (surahNumber != 1) {
      for (var i = 1; i <= surahAyahCount(surahNumber); i++) {
        if (await AudioDownloadService.instance.deleteAudio(
          'ayahs',
          '${formatAyahKey(surahNumber, i)}.mp3',
        )) {
          deletedAny = true;
        }
      }
    }
    return deletedAny;
  }

  /// Calculates total size of downloaded Quran audio files in MB.
  Future<double> calculateDownloadedAudioSizeMB() async {
    return AudioDownloadService.instance.getDownloadedSizeMB();
  }
}

/// نتيجة تخطيط التشغيل أوفلاين من آية معينة (انظر
/// [QuranAudioService.planOfflineAyahPlayback]): الآيات المنزّلة
/// المتتالية من نقطة البدء التي يمكن تشغيلها دون نت، وأول آية
/// غير منزّلة بعدها — عندها يتوقف التشغيل وتُعرض على المستخدم
/// لإكمال التنزيل.
class OfflineAyahPlaybackPlan {
  const OfflineAyahPlaybackPlan({
    required this.playable,
    this.firstMissingAyah,
  });

  /// الآيات المنزّلة المتتالية من نقطة البدء (قد تكون فارغة إن
  /// كانت آية البدء نفسها غير منزّلة).
  final List<Ayah> playable;

  /// أول آية غير منزّلة بعد [playable]، أو null إن كانت كل
  /// الآيات من نقطة البدء حتى نهاية القائمة منزّلة.
  final Ayah? firstMissingAyah;
}
