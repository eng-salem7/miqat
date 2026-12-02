import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/services/misbar_recitation_service.dart';

void main() {
  group('MisbarRecitationService Offline Tests', () {
    const sampleAyah = Ayah(
      number: 1,
      text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      normalizedText: 'بسم الله الرحمن الرحيم',
      numberInSurah: 1,
      juz: 1,
      page: 1,
      surahNumber: 1,
    );

    final sampleSurah = Surah(
      number: 1,
      name: 'الفاتحة',
      englishName: 'Al-Faatiha',
      englishNameTranslation: 'The Opening',
      revelationType: 'Meccan',
      ayahs: [sampleAyah],
    );

    test('generateOptions returns exactly 4 smart offline choices with 1 correct answer', () {
      final options = MisbarRecitationService.instance.generateOptions(
        targetWord: 'الرَّحْمَٰنِ',
        surah: sampleSurah,
        pageAyahs: [sampleAyah],
      );

      expect(options.length, 4);
      final correctCount = options.where((o) => o.isCorrect).length;
      expect(correctCount, 1);
      final correctOption = options.firstWhere((o) => o.isCorrect);
      expect(correctOption.word, 'الرَّحْمَٰنِ');
    });

    test('createQuestionForTargetWord configures sequential Misbar question correctly', () {
      final question = MisbarRecitationService.instance.createQuestionForTargetWord(
        ayah: sampleAyah,
        surah: sampleSurah,
        wordIndexInAyah: 2,
        targetWord: 'الرَّحْمَٰنِ',
        contextBefore: 'بِسْمِ اللَّهِ',
        pageAyahs: [sampleAyah],
      );

      expect(question.targetWord, 'الرَّحْمَٰنِ');
      expect(question.contextBefore, 'بِسْمِ اللَّهِ');
      expect(question.options.length, 4);
      expect(question.correctIndex, inInclusiveRange(0, 3));
      expect(question.options[question.correctIndex].isCorrect, isTrue);
    });
  });
}
