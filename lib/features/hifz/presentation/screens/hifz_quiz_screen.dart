import 'package:flutter/material.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

/// Module 3: شاشة الاختبار التفاعلي (Interactive Quran Quiz Screen)
class HifzQuizScreen extends StatefulWidget {
  const HifzQuizScreen({super.key, required this.questions});

  final List<QuizQuestion> questions;

  @override
  State<HifzQuizScreen> createState() => _HifzQuizScreenState();
}

class _HifzQuizScreenState extends State<HifzQuizScreen> {
  int _currentIndex = 0;
  int _score = 0;
  int? _selectedOptionIndex;
  bool _answered = false;

  // Track missed questions for saving to mistakes log
  final List<QuizQuestion> _missedQuestions = [];

  QuizQuestion get _currentQuestion => widget.questions[_currentIndex];

  void _onOptionSelected(int index) {
    if (_answered) return;

    final option = _currentQuestion.options[index];
    setState(() {
      _selectedOptionIndex = index;
      _answered = true;
      if (option.isCorrect) {
        _score++;
      } else {
        _missedQuestions.add(_currentQuestion);
      }
    });
  }

  void _nextQuestion() {
    if (_currentIndex < widget.questions.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedOptionIndex = null;
        _answered = false;
      });
    } else {
      // Completed! Show summary
      setState(() {
        _currentIndex = widget.questions.length;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = _currentIndex >= widget.questions.length;

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: Text(isCompleted ? 'نتيجة الاختبار' : 'سؤال ${_currentIndex + 1} من ${widget.questions.length}'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: const [ThemeToggleButton()],
      ),
      body: isCompleted ? _buildCompletionScreen() : _buildQuestionScreen(),
    );
  }

  Widget _buildQuestionScreen() {
    final q = _currentQuestion;
    final progress = (_currentIndex + 1) / widget.questions.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Progress Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'الدرجة الحالية: ${toArabicDigits(_score)} / ${toArabicDigits(_currentIndex)}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0B3D2E)),
              ),
              Text(
                '${toArabicDigits(((progress) * 100).toInt())}%',
                style: const TextStyle(color: Color(0xFF8C6D37), fontWeight: FontWeight.bold),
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
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFC5A059)),
            ),
          ),

          const SizedBox(height: 20),

          // Question Type Badge & Surah info
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D2E).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0B3D2E).withAlpha(40)),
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
                style: const TextStyle(fontSize: 12, color: Color(0xFF8C6D37), fontWeight: FontWeight.w600),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Question Prompt Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5D4A3), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(8),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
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

          // 4 Options
          for (int i = 0; i < q.options.length; i++) ...[
            _buildOptionCard(i, q.options[i]),
            const SizedBox(height: 10),
          ],

          // Explanation / Next Button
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
                    const Icon(Icons.info_outline_rounded, color: Color(0xFF8C6D37), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.explanation!,
                        style: const TextStyle(fontFamily: 'Uthmani', fontSize: 14, color: Color(0xFF1B2E24), height: 1.6),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _nextQuestion,
              child: Text(
                _currentIndex < widget.questions.length - 1 ? 'السؤال التالي' : 'عرض النتيجة النهائية',
                style: const TextStyle(fontFamily: 'Amiri', fontSize: 18, fontWeight: FontWeight.bold),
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
        trailingIcon = const Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32));
      } else if (index == _selectedOptionIndex) {
        borderColor = const Color(0xFFD32F2F);
        bgColor = const Color(0xFFFFEBEE);
        textColor = const Color(0xFFB71C1C);
        trailingIcon = const Icon(Icons.cancel_rounded, color: Color(0xFFD32F2F));
      }
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor, width: _answered && (option.isCorrect || index == _selectedOptionIndex) ? 1.8 : 1.0),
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
                  style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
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
    final total = widget.questions.length;
    final percent = ((_score / total) * 100).toInt();

    String grade;
    IconData gradeIcon;

    if (percent >= 90) {
      grade = 'ممتاز! تبارك الرحمن، حفظ متقن وقوي';
      gradeIcon = Icons.military_tech_rounded;
    } else if (percent >= 75) {
      grade = 'جيد جداً! واصل مراجعتك لتبلغ الإتقان التام';
      gradeIcon = Icons.thumb_up_alt_rounded;
    } else if (percent >= 50) {
      grade = 'جيد، يفضل إعادة مراجعة الآيات المتعثرة';
      gradeIcon = Icons.lightbulb_outline_rounded;
    } else {
      grade = 'بحاجة لمزيد من المراجعة والتعاهد';
      gradeIcon = Icons.refresh_rounded;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Score Hero Card
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0B3D2E), Color(0xFF144D3B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0B3D2E).withAlpha(50),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Icon(gradeIcon, size: 54, color: const Color(0xFFC5A059)),
                const SizedBox(height: 12),
                Text(
                  '${toArabicDigits(_score)} / ${toArabicDigits(total)}',
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 38,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'نسبة النجاح: ${toArabicDigits(percent)}%',
                  style: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFFECE4D1),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  grade,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 16,
                    color: Color(0xFFF3E5AB),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Missed Items Section
          if (_missedQuestions.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الأسئلة التي تعثرت بها (${toArabicDigits(_missedQuestions.length)}):',
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B3D2E),
                  ),
                ),
                // Button to save missed items to mistakes log
                TextButton.icon(
                  icon: const Icon(Icons.bookmark_add_rounded, size: 16, color: Color(0xFFD32F2F)),
                  label: const Text('حفظها في «أخطائي»', style: TextStyle(color: Color(0xFFD32F2F), fontSize: 13, fontWeight: FontWeight.bold)),
                  onPressed: _saveMissedToMistakesLog,
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final q in _missedQuestions) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFCDD2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${q.surahName} · الآية ${toArabicDigits(q.ayahNumber)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0B3D2E)),
                        ),
                        Text(
                          q.type.title,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF8C6D37)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      q.explanation ?? q.prompt,
                      style: const TextStyle(fontSize: 12.5, color: Colors.black87, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],

          // Action Buttons: Retake or Return
          ElevatedButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة اختبار جديد', style: TextStyle(fontFamily: 'Amiri', fontSize: 17, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B3D2E),
              foregroundColor: const Color(0xFFECE4D1),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF0B3D2E)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.pop(context); // pop quiz
              Navigator.pop(context); // pop setup
            },
            child: const Text('العودة لقسم الحفظ والمراجعة', style: TextStyle(color: Color(0xFF0B3D2E))),
          ),
        ],
      ),
    );
  }

  Future<void> _saveMissedToMistakesLog() async {
    for (final q in _missedQuestions) {
      final mistake = HifzMistake(
        id: '${q.surahName}_${q.ayahNumber}_${DateTime.now().millisecondsSinceEpoch}',
        surahId: 1, // fallback
        surahName: q.surahName,
        ayahNumber: q.ayahNumber,
        page: q.page,
        wordIndex: 0,
        wordText: q.prompt.length > 25 ? '${q.prompt.substring(0, 25)}...' : q.prompt,
        timestamp: DateTime.now(),
      );
      await MistakesStore.instance.addMistake(mistake);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ الأسئلة المتعثرة في سجل «أخطائي» بنجاح لمراجعتها.'),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }
}
