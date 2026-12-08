import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:miqat/features/quran/data/quran_audio_service.dart';
import 'package:miqat/features/quran/data/quran_repository.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';

/// محاكاة مجلد مستندات التطبيق بمجلد مؤقت، فيكتب
/// [AudioDownloadService] ملفاته فيه أثناء الاختبار.
class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.tempDir);

  final Directory tempDir;

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;
}

Ayah _fakeAyah({
  required int surahNumber,
  required int numberInSurah,
  required int globalNumber,
  int page = 1,
}) {
  return Ayah(
    number: globalNumber,
    numberInSurah: numberInSurah,
    surahNumber: surahNumber,
    text: 'آية تجريبية',
    normalizedText: 'آية تجريبية',
    juz: 30,
    page: page,
  );
}

/// آيات سورة الإخلاص (4 آيات) بأرقامها الحقيقية: السورة 112،
/// وآياتها بالأرقام العامة 6222–6225.
List<Ayah> _ikhlasAyahs() => [
      for (var i = 1; i <= 4; i++)
        _fakeAyah(surahNumber: 112, numberInSurah: i, globalNumber: 6221 + i),
    ];

Future<void> _writeAyahFile(
  Directory docsDir,
  int surahNumber,
  int ayahNumberInSurah,
) async {
  final dir = Directory('${docsDir.path}/miqat_audio/ayahs');
  await dir.create(recursive: true);
  final key = QuranAudioService.formatAyahKey(surahNumber, ayahNumberInSurah);
  await File('${dir.path}/$key.mp3').writeAsBytes([1, 2, 3, 4]);
}

Future<void> _writeSurahMp3(Directory docsDir, int surahNumber) async {
  final dir = Directory('${docsDir.path}/miqat_audio/surahs');
  await dir.create(recursive: true);
  final key = QuranAudioService.formatSurahKey(surahNumber);
  await File('${dir.path}/$key.mp3').writeAsBytes([5, 6, 7, 8]);
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('miqat_audio_test_');
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir);
  });

  tearDownAll(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  tearDown(() async {
    final audioDir = Directory('${tempDir.path}/miqat_audio');
    if (await audioDir.exists()) await audioDir.delete(recursive: true);
  });

  group('جدول أعداد الآيات مقابل بيانات المصحف الفعلية', () {
    test('أعداد السور الـ 114 تطابق assets/data/quran.json', () async {
      final raw = await File('assets/data/quran.json').readAsString();
      final data = parseQuranJson(raw);

      expect(QuranAudioService.surahAyahCounts.length, 114);
      expect(data.surahs.length, 114);
      var total = 0;
      for (final surah in data.surahs) {
        expect(
          QuranAudioService.surahAyahCount(surah.number),
          surah.ayahs.length,
          reason: 'عدد آيات سورة ${surah.number}',
        );
        total += surah.ayahs.length;
      }
      expect(total, 6236);
    });

    test('رقم الآية العام صحيح لأول وآخر آية في المصحف', () {
      expect(QuranAudioService.globalAyahNumber(1, 1), 1);
      expect(QuranAudioService.globalAyahNumber(1, 7), 7);
      expect(QuranAudioService.globalAyahNumber(2, 1), 8);
      expect(QuranAudioService.globalAyahNumber(112, 1), 6222);
      expect(QuranAudioService.globalAyahNumber(114, 6), 6236);
    });
  });

  group('الربط: تنزيل السورة = ملفات آياتها', () {
    test('سورة غير منزّلة إطلاقاً: كل الفحوصات سالبة', () async {
      expect(await QuranAudioService.instance.isSurahDownloaded(112), isFalse);
      expect(
        await QuranAudioService.instance.areSurahAyahFilesDownloaded(112),
        isFalse,
      );
      expect(await QuranAudioService.instance.isAyahOffline(_ikhlasAyahs().first),
          isFalse);
      expect(await QuranAudioService.instance.getDownloadedSurahs(), isNot(contains(112)));
    });

    test('ملفات الآيات الأربع تجعل السورة محمّلة في كل الفحوصات',
        () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      expect(await QuranAudioService.instance.isSurahDownloaded(112), isTrue);
      expect(
        await QuranAudioService.instance.areSurahAyahFilesDownloaded(112),
        isTrue,
      );
      expect(await QuranAudioService.instance.getDownloadedSurahs(), contains(112));
      for (final ayah in _ikhlasAyahs()) {
        expect(await QuranAudioService.instance.isAyahOffline(ayah), isTrue);
      }
    });

    test('ملفات جزئية (آيتان من 4) لا تجعل السورة محمّلة', () async {
      await _writeAyahFile(tempDir, 112, 1);
      await _writeAyahFile(tempDir, 112, 2);
      expect(await QuranAudioService.instance.isSurahDownloaded(112), isFalse);
      expect(
        await QuranAudioService.instance.areSurahAyahFilesDownloaded(112),
        isFalse,
      );
      expect(await QuranAudioService.instance.getDownloadedSurahs(), isNot(contains(112)));
    });

    test('ملف MP3 قديم للسورة كاملة ما زال يُحترم عند القراءة',
        () async {
      await _writeSurahMp3(tempDir, 112);
      expect(await QuranAudioService.instance.isSurahDownloaded(112), isTrue);
      expect(await QuranAudioService.instance.getDownloadedSurahs(), contains(112));
      // لكن ملفات الآيات نفسها غير موجودة — فالتشغيل على مستوى
      // الآية ما زال يحتاج تنزيلها.
      expect(
        await QuranAudioService.instance.areSurahAyahFilesDownloaded(112),
        isFalse,
      );
    });
  });

  group('التشغيل من ملفات منزّلة بلا اتصال', () {
    test('تشغيل آية منزّلة يعيد مصدر ملف محلي لا رابط شبكة', () async {
      await _writeAyahFile(tempDir, 112, 1);
      final source = await QuranAudioService.instance
          .resolveAyahAudioSource(_ikhlasAyahs().first);
      expect(source, isA<UriAudioSource>());
      expect((source as UriAudioSource).uri.scheme, 'file');
      expect((source).uri.path, endsWith('112001.mp3'));
    });

    test('تشغيل آية غير منزّلة يعيد رابط بث (لا ملف)', () async {
      final source = await QuranAudioService.instance
          .resolveAyahAudioSource(_ikhlasAyahs()[2]);
      expect(source, isA<UriAudioSource>());
      expect((source as UriAudioSource).uri.scheme, 'https');
    });

    test('تشغيل سورة من ملفات آياتها يدمجها في قائمة واحدة', () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      final source =
          await QuranAudioService.instance.resolveSurahAudioSource(112);
      expect(source, isA<ConcatenatingAudioSource>());
      final children = (source as ConcatenatingAudioSource).children;
      expect(children.length, 4);
      for (final child in children) {
        expect(child, isA<UriAudioSource>());
        expect((child as UriAudioSource).uri.scheme, 'file');
      }
    });

    test('تشغيل سورة بملف MP3 قديم يعيد الملف نفسه لا قائمة', () async {
      await _writeSurahMp3(tempDir, 112);
      final source =
          await QuranAudioService.instance.resolveSurahAudioSource(112);
      expect(source, isA<UriAudioSource>());
      expect((source as UriAudioSource).uri.scheme, 'file');
      expect((source).uri.path, endsWith('112.mp3'));
    });
  });

  group('التشغيل المتتابع أوفلاين (خطة التشغيل)', () {
    test('كل الآيات منزّلة: الخطة كاملة بلا آية مفقودة', () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      final plan = await QuranAudioService.instance
          .planOfflineAyahPlayback(_ikhlasAyahs(), 0);
      expect(plan.playable.length, 4);
      expect(plan.firstMissingAyah, isNull);
    });

    test('البدء من الآية 2 المنزّلة يكمل 3 و4 فقط', () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      final plan = await QuranAudioService.instance
          .planOfflineAyahPlayback(_ikhlasAyahs(), 1);
      expect(
        plan.playable.map((a) => a.numberInSurah).toList(),
        [2, 3, 4],
      );
      expect(plan.firstMissingAyah, isNull);
    });

    test('انقطاع عند الآية 3: التشغيل حتى 2 وأول مفقودة هي 3',
        () async {
      await _writeAyahFile(tempDir, 112, 1);
      await _writeAyahFile(tempDir, 112, 2);
      final plan = await QuranAudioService.instance
          .planOfflineAyahPlayback(_ikhlasAyahs(), 0);
      expect(
        plan.playable.map((a) => a.numberInSurah).toList(),
        [1, 2],
      );
      expect(plan.firstMissingAyah?.numberInSurah, 3);
    });

    test('آية البدء نفسها غير منزّلة: الخطة فارغة والمفقودة هي البدء',
        () async {
      await _writeAyahFile(tempDir, 112, 2);
      await _writeAyahFile(tempDir, 112, 3);
      final plan = await QuranAudioService.instance
          .planOfflineAyahPlayback(_ikhlasAyahs(), 0);
      expect(plan.playable, isEmpty);
      expect(plan.firstMissingAyah?.numberInSurah, 1);
    });
  });

  group('عدم إعادة تنزيل المنزّل', () {
    test('downloadSurah لسورة منزّلة كاملة يكتمل بلا أي طلب شبكة',
        () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      final before = <String, List<int>>{};
      for (var i = 1; i <= 4; i++) {
        final key = QuranAudioService.formatAyahKey(112, i);
        before[key] = await File(
          '${tempDir.path}/miqat_audio/ayahs/$key.mp3',
        ).readAsBytes();
      }
      final progresses = <double>[];
      await QuranAudioService.instance.downloadSurah(
        112,
        onProgress: progresses.add,
      );
      expect(progresses.last, 1.0);
      for (var i = 1; i <= 4; i++) {
        final key = QuranAudioService.formatAyahKey(112, i);
        expect(
          await File('${tempDir.path}/miqat_audio/ayahs/$key.mp3')
              .readAsBytes(),
          before[key],
          reason: 'ملف $key لم يُعاد تنزيله أو يُستبدل',
        );
      }
    });

    test('downloadSurahAyahs لسورة منزّلة يبلّغ «جاهزة محلياً» لكل آية',
        () async {
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      final statuses = <String>[];
      await QuranAudioService.instance.downloadSurahAyahs(
        _ikhlasAyahs(),
        onProgress: (_, status) => statuses.add(status),
      );
      expect(statuses, hasLength(4));
      expect(statuses.every((s) => s.contains('جاهزة محلياً')), isTrue);
    });
  });

  group('حذف السورة يمسح المخزنين معاً', () {
    test('يحذف ملف MP3 القديم وملفات الآيات ويعيد true', () async {
      await _writeSurahMp3(tempDir, 112);
      for (var i = 1; i <= 4; i++) {
        await _writeAyahFile(tempDir, 112, i);
      }
      expect(await QuranAudioService.instance.deleteSurah(112), isTrue);
      expect(await QuranAudioService.instance.isSurahDownloaded(112),
          isFalse);
      expect(
        await File('${tempDir.path}/miqat_audio/surahs/112.mp3').exists(),
        isFalse,
      );
      expect(
        await File('${tempDir.path}/miqat_audio/ayahs/112001.mp3').exists(),
        isFalse,
      );
    });

    test('حذف سورة غير منزّلة يعيد false', () async {
      expect(await QuranAudioService.instance.deleteSurah(112), isFalse);
    });
  });
}
