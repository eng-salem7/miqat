import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/features/hifz/data/daily_review_service.dart';
import 'package:miqat/features/hifz/data/daily_review_store.dart';
import 'package:miqat/features/hifz/data/hifz_activity_store.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

/// الاختبار اليومي للمراجعة (تكرار متباعد، بأسلوب مسبار).
///
/// يبدأ بالأخطاء المستحقة اليوم — سؤال «كلمة ناقصة» على آية الخطأ
/// نفسه — ثم أسئلة عامة من سور الأخطاء. الإجابة الصحيحة تقدّم الخطأ
/// في سلسلة المراجعة، والخطأ يزول بعد 3 إجابات صحيحة متتالية،
/// والإجابة الخاطئة تعيده للمراجعة غداً.
class DailyReviewScreen extends ConsumerStatefulWidget {
  const DailyReviewScreen({super.key});

  @override
  ConsumerState<DailyReviewScreen> createState() => _DailyReviewScreenState();
}

class _DailyReviewScreenState extends ConsumerState<DailyReviewScreen> {
  final MistakesStore _mistakesStore = MistakesStore.instance;

  bool _isLoading = true;
  int _loadAttempts = 0;
  List<DailyReviewQuestion> _questions = [];
  int _upcomingCount = 0;
  bool _reviewedToday = false;
  (int, int) _lastResult = (0, 0);

  int _currentIndex = 0;
  int _score = 0;
  int _masteredCount = 0;
  int? _selectedOptionIndex;
  bool _answered = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _loadPlan();
  }

  Future<void> _loadPlan() async {
    final data = ref.read(quranDataProvider).valueOrNull;
    if (data == null) {
      // انتظر تحميل القرآن ثم أعد المحاولة (بحد أقصى ~6 ثوانٍ).
      _loadAttempts++;
      if (_loadAttempts > 20) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) _loadPlan();
      return;
    }
    final due = await _mistakesStore.dueMistakes();
    final all = await _mistakesStore.getMistakes();
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    var upcoming = 0;
    for (final m in all) {
      final next = m.nextReviewAt;
      if (m.consecutiveCorrect < 3 &&
          next != null &&
          DateTime(next.year, next.month, next.day).isAfter(todayDay)) {
        upcoming++;
      }
    }
    final questions = DailyReviewService.buildQuestions(
      quranData: data,
      dueMistakes: due,
      count: 10,
    );
    final reviewedToday = await DailyReviewStore.instance.reviewedToday();
    final lastResult = await DailyReviewStore.instance.lastResult();
    if (mounted) {
      setState(() {
        _questions = questions;
        _upcomingCount = upcoming;
        _reviewedToday = reviewedToday;
        _lastResult = lastResult;
        _isLoading = false;
      });
    }
  }

  DailyReviewQuestion get _currentQuestion => _questions[_currentIndex];

  Future<void> _onOptionSelected(int index) async {
    if (_answered) return;
    final question = _currentQuestion;
    final option = question.question.options[index];
    var mastered = false;
    if (question.mistakeId != null) {
      if (option.isCorrect) {
        mastered =
            await _mistakesStore.markCorrect(question.mistakeId!);
      } else {
        await _mistakesStore.markIncorrect(question.mistakeId!);
      }
    }
    if (mounted) {
      setState(() {
        _selectedOptionIndex = index;
        _answered = true;
        if (option.isCorrect) _score++;
        if (mastered) _masteredCount++;
      });
    }
  }

  void _nextQuestion() {
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedOptionIndex = null;
        _answered = false;
      });
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    await DailyReviewStore.instance.saveCompleted(
      total: _questions.length,
      score: _score,
    );
    // سجّل نشاط اليوم في تقويم الالتزام (آية لكل سؤال).
    await HifzActivityStore.instance.recordActivity(ayahs: _questions.length);
    if (mounted) setState(() => _finished = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الاختبار اليومي'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: const [ThemeToggleButton()],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF0B3D2E)))
          : _questions.isEmpty
              ? _buildEmptyState()
              : _finished
                  ? _buildCompletionScreen()
                  : _buildQuestionScreen(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0B3D2E).withAlpha(15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline_rounded,
                size: 64,
                color: Color(0xFF0B3D2E),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _reviewedToday
                  ? 'أكملت اختبار اليوم — لا شيء مستحق للمراجعة'
                  : 'لا شيء مستحق للمراجعة اليوم',
              style: const TextStyle(
                fontFamily: 'Amiri',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0B3D2E),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _upcomingCount > 0
                  ? 'لديك ${toArabicDigits(_upcomingCount)} أخطاء ستعود للمراجعة في الأيام القادمة (تكرار متباعد).'
                  : 'ما شاء الله! لا أخطاء مسجلة. سمّع سورة جديدة وستظهر أخطاؤها هنا للمراجعة.',
              style: const TextStyle(
                  fontSize: 14, color: Colors.black54, height: 1.6),
              textAlign: TextAlign.center,
            ),
            if (_lastResult.$1 > 0) ...[
              const SizedBox(height: 12),
              Text(
                'آخر اختبار يومي: ${toArabicDigits(_lastResult.$2)} / ${toArabicDigits(_lastResult.$1)} صحيحة.',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.mic_rounded),
              label: const Text('ابدأ تسميعاً جديداً'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0B3D2E),
                foregroundColor: const Color(0xFFECE4D1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => context.push('/hifz/tasmee'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.quiz_rounded),
              label: const Text('اختبر حفظك (اختبار عام)'),
              onPressed: () => context.push('/hifz/quiz'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionScreen() {
    final q = _currentQuestion.question;
    final progress = (_currentIndex + 1) / _questions.length;
    final isMistakeQuestion = _currentQuestion.mistakeId != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'الدرجة الحالية: ${toArabicDigits(_score)} / ${toArabicDigits(_currentIndex)}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Color(0xFF0B3D2E)),
              ),
              Text(
                '${toArabicDigits(((progress) * 100).toInt())}%',
                style: const TextStyle(
                    color: Color(0xFF8C6D37), fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.grey[200],
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFC5A059),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D2E).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFF0B3D2E).withAlpha(40)),
                ),
                child: Row(
                  children: [
                    Icon(q.type.icon, size: 16, color: const Color(0xFF0B3D2E)),
                    const SizedBox(width: 6),
                    Text(
                      q.type.title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${q.surahName} · صفحة ${toArabicDigits(q.page)}',
                style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8C6D37),
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          if (isMistakeQuestion) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFCDD2)),
              ),
              child: const Text(
                'سؤال من سجل «أخطائي» — أجب صحيحاً 3 مرات متتالية ليتقن الخطأ ويزول.',
                style: TextStyle(fontSize: 12, color: Color(0xFFB71C1C)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: const Color(0xFFE5D4A3), width: 1.2),
            ),
            child: Text(
              q.prompt,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Uthmani',
                fontSize: 20,
                height: 1.9,
                color: Color(0xFF1B2E24),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < q.options.length; i++) ...[
            _buildOptionCard(i, q.options[i]),
            const SizedBox(height: 10),
          ],
          if (_answered) ...[
            const SizedBox(height: 12),
            if (q.explanation != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF7EE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5D4A3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        color: Color(0xFF8C6D37), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.explanation!,
                        style: const TextStyle(
                            fontFamily: 'Uthmani',
                            fontSize: 14,
                            color: Color(0xFF1B2E24),
                            height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0B3D2E),
                foregroundColor: const Color(0xFFECE4D1),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _nextQuestion,
              child: Text(
                _currentIndex < _questions.length - 1
                    ? 'السؤال التالي'
                    : 'عرض النتيجة النهائية',
                style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOptionCard(int index, QuizOption option) {
    Color borderColor = const Color(0xFFE5D4A3);
    Color bgColor = Colors.white;
    Color textColor = const Color(0xFF1B2E24);
    Widget? trailingIcon;

    if (_answered) {
      if (option.isCorrect) {
        borderColor = const Color(0xFF2E7D32);
        bgColor = const Color(0xFFE8F5E9);
        textColor = const Color(0xFF1B5E20);
        trailingIcon =
            const Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32));
      } else if (index == _selectedOptionIndex) {
        borderColor = const Color(0xFFD32F2F);
        bgColor = const Color(0xFFFFEBEE);
        textColor = const Color(0xFFB71C1C);
        trailingIcon =
            const Icon(Icons.cancel_rounded, color: Color(0xFFD32F2F));
      }
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
            color: borderColor,
            width: _answered &&
                    (option.isCorrect || index == _selectedOptionIndex)
                ? 1.8
                : 1.0),
      ),
      color: bgColor,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _answered ? null : () => _onOptionSelected(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: borderColor.withAlpha(30),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  toArabicDigits(index + 1),
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: textColor),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  option.text,
                  style: TextStyle(
                    fontFamily: 'Uthmani',
                    fontSize: 17,
                    height: 1.6,
                    color: textColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailingIcon != null) trailingIcon,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompletionScreen() {
    final total = _questions.length;
    final percent =
        total == 0 ? 0 : ((_score / total) * 100).toInt();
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
                const Icon(Icons.emoji_events_rounded,
                    color: Color(0xFFC5A059), size: 48),
                const SizedBox(height: 10),
                Text(
                  'نتيجة اختبار اليوم: ${toArabicDigits(_score)} / ${toArabicDigits(total)} (${toArabicDigits(percent)}%)',
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  _masteredCount > 0
                      ? 'أتقنت ${toArabicDigits(_masteredCount)} أخطاء اليوم وحُذفت من سجل «أخطائي». بارك الله فيك!'
                      : 'واصل المراجعة غداً، وستعود الأخطاء المتبقية حسب التكرار المتباعد.',
                  style: const TextStyle(color: Color(0xFFECE4D1)),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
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
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => context.push('/hifz/mistakes'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.mic_rounded),
            label: const Text('تسميع جديد'),
            onPressed: () => context.push('/hifz/tasmee'),
          ),
        ],
      ),
    );
  }
}
