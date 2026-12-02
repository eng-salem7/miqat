import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Centralized On-Demand Audio Download and Smart Playback Service.
///
/// Features:
/// 1. Uses [Dio] and [path_provider] to download Surahs, Ayahs, and Lectures.
/// 2. Atomic downloads using `.tmp` files to prevent corrupted offline files.
/// 3. Smart Playback: Plays from local storage if available, otherwise streams from network.
/// 4. UI helper states: `Icons.cloud_download`, `CircularProgressIndicator`, and `Icons.cloud_done`.
class AudioDownloadService {
  AudioDownloadService._();
  static final AudioDownloadService instance = AudioDownloadService._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
      followRedirects: true,
      maxRedirects: 5,
    ),
  );

  Directory? _appDocsDir;

  Future<Directory?> _getCategoryDirectory(String category) async {
    if (kIsWeb) return null;
    try {
      _appDocsDir ??= await getApplicationDocumentsDirectory();
      final dir = Directory('${_appDocsDir!.path}/miqat_audio/$category');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (e) {
      debugPrint('Error getting directory for $category: $e');
      return null;
    }
  }

  /// فحص اتصال بسيط قبل التحميل المجمّع: طلب HEAD قصير إلى خادم
  /// التلاوة. أي رد من الخادم (حتى خطأ HTTP) يعني وجود اتصال؛
  /// الفشل الحقيقي هو انعدام الرد إطلاقاً (لا إنترنت).
  /// ملاحظة: لا يوجد في Dart فحص مساحة تخزين حرة قياسي دون إضافة
  /// خارجية، لذلك تُعرض تقديرات الحجم في الواجهة بدلاً من فحص
  /// المساحة الفعلي (انظر QuranAudioService.estimatedFullQuranSizeMB).
  Future<bool> hasNetwork() async {
    if (kIsWeb) return true;
    try {
      await _dio.head(
        'https://everyayah.com/data/Alafasy_128kbps/',
        options: Options(
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      return true;
    } on DioException catch (e) {
      return e.response != null;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether a local audio file exists and has non-zero size.
  Future<bool> isDownloaded(String category, String fileName) async {
    if (kIsWeb) return false;
    try {
      final dir = await _getCategoryDirectory(category);
      if (dir == null) return false;
      final file = File('${dir.path}/$fileName');
      return await file.exists() && (await file.length()) > 0;
    } catch (_) {
      return false;
    }
  }

  /// Returns the local file path if downloaded, or null otherwise.
  Future<String?> getLocalFilePath(String category, String fileName) async {
    if (kIsWeb) return null;
    try {
      final dir = await _getCategoryDirectory(category);
      if (dir == null) return null;
      final file = File('${dir.path}/$fileName');
      if (await file.exists() && (await file.length()) > 0) {
        return file.path;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Ensures storage and audio permissions are granted on Android before saving files.
  Future<bool> ensureStoragePermissions() async {
    if (kIsWeb) return true;
    try {
      if (Platform.isAndroid) {
        // Android 13+ (API 33+) granular audio permission
        final audioStatus = await Permission.audio.status;
        if (!audioStatus.isGranted && !audioStatus.isPermanentlyDenied) {
          await Permission.audio.request();
        }

        // Android 12 and below storage permission
        final storageStatus = await Permission.storage.status;
        if (!storageStatus.isGranted && !storageStatus.isPermanentlyDenied) {
          await Permission.storage.request();
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error requesting storage/audio permissions: $e');
      return true;
    }
  }

  /// Downloads an audio file from [url] into `miqat_audio/$category/$fileName`.
  /// Emits progress between 0.0 and 1.0 via [onProgress].
  Future<void> downloadAudio({
    required String url,
    required String category,
    required String fileName,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError('Download is not supported on Web platform.');
    }

    // Request runtime storage/audio permissions if needed
    await ensureStoragePermissions();

    final dir = await _getCategoryDirectory(category);
    if (dir == null) {
      throw Exception('تعذر الوصول إلى وحدة التخزين في الجهاز');
    }

    final targetPath = '${dir.path}/$fileName';
    final tempPath = '$targetPath.tmp';

    try {
      await _dio.download(
        url,
        tempPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress(received / total);
          }
        },
      );

      final tempFile = File(tempPath);
      if (await tempFile.exists()) {
        final targetFile = File(targetPath);
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await tempFile.rename(targetPath);
        onProgress(1.0);
      }
    } catch (e) {
      final tempFile = File(tempPath);
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Deletes a downloaded local audio file to free storage space.
  Future<bool> deleteAudio(String category, String fileName) async {
    if (kIsWeb) return false;
    try {
      final dir = await _getCategoryDirectory(category);
      if (dir == null) return false;
      final file = File('${dir.path}/$fileName');
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Smart AudioSource Creator:
  /// 1. If local file exists, returns [AudioSource.file] (Offline).
  /// 2. Otherwise returns [AudioSource.uri] with the network URL (Online streaming).
  Future<AudioSource> resolveSmartAudioSource({
    required String remoteUrl,
    required String category,
    required String fileName,
    required String mediaId,
    required String title,
    String? artist,
    Uri? artUri,
    dynamic customTag,
  }) async {
    final localPath = await getLocalFilePath(category, fileName);

    final MediaItem tag = (customTag is MediaItem)
        ? customTag
        : MediaItem(
            id: mediaId,
            title: title,
            artist: artist ?? 'ميقات',
            artUri: artUri,
          );

    if (localPath != null) {
      final file = File(localPath);
      if (await file.exists() && (await file.length()) > 0) {
        debugPrint('[SmartAudio] Playing OFFLINE from local file: $localPath');
        return AudioSource.file(localPath, tag: tag);
      }
    }

    debugPrint('[SmartAudio] Playing ONLINE streaming from: $remoteUrl');
    return AudioSource.uri(Uri.parse(remoteUrl), tag: tag);
  }

  /// Calculates total size in MB for a specific category or all downloads.
  Future<double> getDownloadedSizeMB([String? category]) async {
    if (kIsWeb) return 0.0;
    try {
      _appDocsDir ??= await getApplicationDocumentsDirectory();
      final targetPath = category != null
          ? '${_appDocsDir!.path}/miqat_audio/$category'
          : '${_appDocsDir!.path}/miqat_audio';
      final dir = Directory(targetPath);
      if (!await dir.exists()) return 0.0;

      var totalBytes = 0;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File && entity.path.endsWith('.mp3')) {
          totalBytes += await entity.length();
        }
      }
      return totalBytes / (1024 * 1024);
    } catch (_) {
      return 0.0;
    }
  }
}
