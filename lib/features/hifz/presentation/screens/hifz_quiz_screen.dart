import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/data/recitation_engine.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

/// Module 3: شاشة الاختبار التفاعلي (Interactive Quran Quiz Screen).
///
/// ثلاثة أشكال من الأسئلة:
/// - اختيار من متعدد (الأنواع الكلاسيكية + الجديدة)،
/// - ترتيب الآيات (سحب وإفلات ثم تحقق)،
/// - تسميع مقطع «اقرأ من … إلى …» بالميكروفون مع محرك التسميع
///   نفسه، وتقييم ذاتي احتياطي إن تعذّر التعرف الصوتي.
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

  // --- ترتيب الآيات ---
  List<Ayah> _orderItems = [];
  bool _orderChecked = false;

  // --- تسميع المقطع (عبر TasmeeListener المشترك) ---
  late final TasmeeListener _reciteListener;
  StreamSubscription<TasmeeListenerState>? _reciteStateSubscription;
  StreamSubscription<TasmeeListenResult>? _reciteResultSubscription;
  List<RecitationToken> _reciteTokens = [];
  bool _reciteStarting = false;
  bool _reciteListening = false;
  String? _reciteError;
  String _reciteHeard = '';
  String _reciteFinals = '';
  RecitationAlignment? _reciteAlignment;
  double? _reciteAccuracy;
  bool _reciteRevealed = false;
  bool _reciteSelfAssessed = false;
  // زر التسميع المضغوط: أوف لاين أساسي، وأون لاين مستقل.
  TasmeeSpeechMode _reciteMode = TasmeeSpeechMode.offlineOnly;

  QuizQuestion get _currentQuestion => widget.questions[_currentIndex];

  @override
  void initState() {
    super.initState();
    _reciteListener = TasmeeListener(recognizer: SpeechToTextRecognizer());
    _reciteStateSubscription = _reciteListener.states.listen((state) {
      if (!mounted) return;
      if (state == TasmeeListenerState.error) {
        setState(() {
          _reciteListening = false;
          _reciteStarting = false;
          _reciteError =
              _reciteListener.lastErrorMessage ??
              'تعذّر التعرف الصوتي — أعد المحاولة، أو قيّم نفسك بنفسك.';
        });
      }
    });
    _reciteResultSubscription = _reciteListener.results.listen((result) {
      if (!mounted) return;
      if (!_reciteStarting && !_reciteListening) return;
      if (result.isFinal) {
        _reciteFinals = '$_reciteFinals ${result.text}'.trim();
        setState(() {
          _reciteHeard = '';
        });
      } else {
        setState(() {
          _reciteHeard = result.text;
        });
      }
    });
    _resetQuestionState();
  }

  @override
  void dispose() {
    unawaited(_reciteListener.stop());
    _reciteStateSubscription?.cancel();
    _reciteResultSubscription?.cancel();
    _reciteListener.dispose();
    super.dispose();
  }

  /// يهيئ حالة السؤال الحالي (ترتيب/تسميع) عند فتحه.
  void _resetQuestionState() {
    final q = _currentQuestion;
    _selectedOptionIndex = null;
    _answered = false;
    if (q.type == QuizType.orderAyahs) {
      _orderItems = List<Ayah>.from(q.orderAyahs ?? const []);
      _orderChecked = false;
    } else {
      _orderItems = [];
      _orderChecked = false;
    }
    if (q.type == QuizType.recitePassage) {
      _reciteTokens = RecitationEngine.buildTokens(q.passageAyahs ?? const []);
      _reciteStarting = false;
      _reciteListening = false;
      _reciteError = null;
      _reciteHeard = '';
      _reciteFinals = '';
      _reciteAlignment = null;
      _reciteAccuracy = null;
      _reciteRevealed = false;
      _reciteSelfAssessed = false;
    }
  }

  /// يعلّم السؤال مجاباً ويحسبه في الدرجة (مرة واحدة فقط).
  void _markAnswered({required bool correct}) {
    if (_answered) return;
    setState(() {
      _answered = true;
      if (correct) {
        _score++;
      } else {
        _missedQuestions.add(_currentQuestion);
      }
    });
  }

  void _onOptionSelected(int index) {
    if (_answered) return;

    final option = _currentQuestion.options[index];
    setState(() {
      _selectedOptionIndex = index;
    });
    _markAnswered(correct: option.isCorrect);
  }

  void _nextQuestion() {
    if (_reciteListening) {
      unawaited(_reciteListener.stop());
    }
    if (_currentIndex < widget.questions.length - 1) {
      setState(() {
        _currentIndex++;
      });
      _resetQuestionState();
    } else {
      // Completed! Show summary
      setState(() {
        _currentIndex = widget.questions.length;
      });
    }
  }

  // ---------------- ترتيب الآيات ----------------

  List<Ayah> get _orderSorted {
    final sorted = List<Ayah>.from(_orderItems)
      ..sort((a, b) => a.numberInSurah.compareTo(b.numberInSurah));
    return sorted;
  }

  void _checkOrder() {
    if (_answered) return;
    final sorted = _orderSorted;
    var correct = 0;
    for (var i = 0; i < _orderItems.length; i++) {
      if (_orderItems[i].numberInSurah == sorted[i].numberInSurah) correct++;
    }
    setState(() {
      _orderChecked = true;
    });
    _markAnswered(
      correct: correct == _orderItems.length && _orderItems.isNotEmpty,
    );
  }

  // ---------------- تسميع المقطع ----------------

  Future<void> _startRecitation(TasmeeSpeechMode mode) async {
    if (_reciteStarting || _reciteListening || _answered) return;
    final requestedMode = mode.explicitTasmeeMode;
    final micStatus = await Permission.microphone.request();
    if (micStatus.isDenied ||
        micStatus.isPermanentlyDenied ||
        micStatus.isRestricted) {
      if (mounted) {
        setState(() {
          _reciteMode = requestedMode;
          _reciteError =
              'إذن الميكروفون مرفوض — امنحه من إعدادات التطبيق للتسميع الصوتي، أو قيّم نفسك بنفسك.';
        });
      }
      return;
    }
    setState(() {
      _reciteMode = requestedMode;
      _reciteStarting = true;
      _reciteError = null;
      _reciteHeard = '';
      _reciteFinals = '';
      _reciteAlignment = null;
      _reciteAccuracy = null;
    });
    unawaited(TasmeeSpeech.saveMode(requestedMode));

    try {
      final online = requestedMode.isOnline;
      if (online && !await TasmeeSpeech.hasInternet()) {
        if (!mounted) return;
        setState(() {
          _reciteStarting = false;
          _reciteError =
              'لا يوجد إنترنت للتسميع أون لاين — تحقق من الاتصال أو اضغط زر «أوف لاين»، أو قيّم نفسك بنفسك.';
        });
        return;
      }

      final initFailure = await _reciteListener.ensureInitialized();
      if (!mounted) return;
      if (initFailure != null) {
        setState(() {
          _reciteStarting = false;
          _reciteError = online
              ? 'تعذّر بدء التعرف الصوتي أون لاين — تحقق من الإنترنت وخدمة التعرف، أو اضغط زر «أوف لاين».'
              : 'تعذّر بدء التعرف الصوتي أوف لاين — تأكد من الميكروفون والحزمة العربية، أو اضغط زر «أون لاين».';
        });
        return;
      }

      final locales = await _reciteListener.availableLocales();
      final arabicLocale = TasmeeSpeech.pickArabicLocale(
        locales.map((l) => l.localeId),
      );
      if (!mounted) return;
      if (!online && arabicLocale == null) {
        setState(() {
          _reciteStarting = false;
          _reciteError =
              'الحزمة العربية أوف لاين غير متاحة على هذا الجهاز — نزّلها أو اضغط زر «أون لاين»، أو قيّم نفسك بنفسك.';
        });
        return;
      }
      final localeId = arabicLocale ?? 'ar-SA';

      // الوضع المضغوط وحده يُجرَّب؛ لا رجوع تلقائياً للوضع الآخر.
      final failure = await _reciteListener.startListening(
        localeId: localeId,
        onDevice: !online,
        // إملاء متصل بمهلة صمت طويلة: يستمع حتى يوقفه
        // المستخدم بنفسه، لا عند أول وقفة.
        listenMode: TasmeeListenMode.dictation,
        pauseFor: const Duration(seconds: 30),
        listenFor: const Duration(hours: 1),
      );
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _reciteStarting = false;
          _reciteError = online
              ? '${failure.message} أو اضغط زر «أوف لاين»، أو قيّم نفسك بنفسك.'
              : '${failure.message} أو قيّم نفسك بنفسك.';
        });
        return;
      }
      setState(() {
        _reciteStarting = false;
        _reciteListening = true;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _reciteStarting = false;
          _reciteError = TasmeeSpeech.describeError(e);
        });
      }
    }
  }

  Future<void> _stopRecitation() async {
    if (!_reciteListening) return;
    await _reciteListener.stop();
    if (!mounted) return;
    // البسملة تُقال عند بداية السورة لكنها ليست من الآية 1،
    // فتُحذف من الكلام المنطوق قبل المطابقة حتى لا تُحسب أخطاء.
    final spoken = stripLeadingBasmalaWords(
      RecitationEngine.normalizeSpoken(_reciteFinals),
    );
    final alignment = RecitationEngine.align(
      tokens: _reciteTokens,
      startIndex: 0,
      spokenWords: spoken,
    );
    final total = _reciteTokens.length;
    final accuracy = total == 0 ? 0.0 : alignment.correctCount / total;
    setState(() {
      _reciteListening = false;
      _reciteAlignment = alignment;
      _reciteAccuracy = accuracy;
    });
    // دقة 80% فأكثر تُحسب صحيحة.
    _markAnswered(correct: accuracy >= 0.8);
  }

  /// تقييم ذاتي احتياطي عند تعذّر التعرف الصوتي.
  void _selfAssess(bool correct) {
    if (_answered) return;
    setState(() {
      _reciteSelfAssessed = true;
    });
    _markAnswered(correct: correct);
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = _currentIndex >= widget.questions.length;

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: Text(
          isCompleted
              ? 'نتيجة الاختبار'
              : 'سؤال ${_currentIndex + 1} من ${widget.questions.length}',
        ),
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
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0B3D2E),
                ),
              ),
              Text(
                '${toArabicDigits(((progress) * 100).toInt())}%',
                style: const TextStyle(
                  color: Color(0xFF8C6D37),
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
              backgroundColor: Colors.grey[200],
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFC5A059),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Question Type Badge & Surah info
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D2E).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF0B3D2E).withAlpha(40),
                  ),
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
                  fontWeight: FontWeight.w600,
                ),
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

          // Question body by type
          if (q.type == QuizType.orderAyahs)
            _buildOrderBody()
          else if (q.type == QuizType.recitePassage)
            _buildReciteBody()
          else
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
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFF8C6D37),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.explanation!,
                        style: const TextStyle(
                          fontFamily: 'Uthmani',
                          fontSize: 14,
                          color: Color(0xFF1B2E24),
                          height: 1.6,
                        ),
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
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _nextQuestion,
              child: Text(
                _currentIndex < widget.questions.length - 1
                    ? 'السؤال التالي'
                    : 'عرض النتيجة النهائية',
                style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- جسم سؤال الترتيب ----------------

  Widget _buildOrderBody() {
    final sorted = _orderSorted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'اسحب الآيات لإعادة ترتيبها، ثم اضغط «تحقق من الترتيب»:',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF8C6D37),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _orderItems.length,
          onReorderItem: (oldIndex, newIndex) {
            if (_answered) return;
            setState(() {
              final item = _orderItems.removeAt(oldIndex);
              _orderItems.insert(newIndex, item);
            });
          },
          itemBuilder: (context, index) {
            final ayah = _orderItems[index];
            final isCorrectPosition =
                _orderChecked &&
                ayah.numberInSurah == sorted[index].numberInSurah;
            final borderColor = !_orderChecked
                ? const Color(0xFFE5D4A3)
                : isCorrectPosition
                ? const Color(0xFF2E7D32)
                : const Color(0xFFD32F2F);
            return Card(
              key: ValueKey(ayah.number),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: borderColor,
                  width: _orderChecked ? 1.8 : 1.0,
                ),
              ),
              color: !_orderChecked
                  ? Colors.white
                  : isCorrectPosition
                  ? const Color(0xFFE8F5E9)
                  : const Color(0xFFFFEBEE),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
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
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B2E24),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        ayah.text,
                        style: const TextStyle(
                          fontFamily: 'Uthmani',
                          fontSize: 17,
                          height: 1.8,
                          color: Color(0xFF1B2E24),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_orderChecked)
                      Icon(
                        isCorrectPosition
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        color: isCorrectPosition
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFD32F2F),
                      )
                    else
                      const Icon(
                        Icons.drag_handle_rounded,
                        color: Color(0xFF8C6D37),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        if (!_answered) ...[
          const SizedBox(height: 6),
          ElevatedButton.icon(
            icon: const Icon(Icons.check_rounded),
            label: const Text(
              'تحقق من الترتيب',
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
            onPressed: _checkOrder,
          ),
        ],
      ],
    );
  }

  // ---------------- جسم سؤال التسميع ----------------

  Widget _buildReciteBody() {
    final q = _currentQuestion;
    final passage = q.passageAyahs ?? const <Ayah>[];
    final accuracy = _reciteAccuracy;
    final alignment = _reciteAlignment;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFAF7EE),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5D4A3)),
          ),
          child: const Text(
            'المقطع مخفي — اقرأه من حفظك بالميكروفون، وستظهر نتيجتك كلمة كلمة.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF8C6D37),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // زرّا التسميع: أوف لاين الأساسي، وأون لاين المستقل.
        if (!_answered &&
            !_reciteListening &&
            alignment == null &&
            !_reciteSelfAssessed) ...[
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: _reciteStarting && !_reciteMode.isOnline
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.wifi_off_rounded),
                  label: const Text(
                    'تسميع أوف لاين',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3D2E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _reciteStarting
                      ? null
                      : () => _startRecitation(TasmeeSpeechMode.offlineOnly),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: _reciteStarting && _reciteMode.isOnline
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_rounded),
                  label: const Text(
                    'تسميع أون لاين',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1565C0),
                    side: const BorderSide(
                      color: Color(0xFF1565C0),
                      width: 1.4,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _reciteStarting
                      ? null
                      : () => _startRecitation(TasmeeSpeechMode.onlineOnly),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _reciteStarting
                ? 'جارٍ بدء التسميع ${_reciteMode.isOnline ? 'أون لاين' : 'أوف لاين'}…'
                : '«أوف لاين» يعمل دون إنترنت بالحزمة العربية، و«أون لاين» يحتاج إنترنت.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0B3D2E),
            ),
          ),
          if (_reciteError != null) ...[
            const SizedBox(height: 12),
            Text(
              _reciteError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFFB71C1C),
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _selfAssess(false),
            child: const Text(
              'لا أستطيع استخدام الميكروفون — قيّم نفسك بنفسك',
              style: TextStyle(color: Color(0xFF8C6D37), fontSize: 13),
            ),
          ),
        ],

        // أثناء الاستماع
        if (_reciteListening) ...[
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFD32F2F),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD32F2F).withAlpha(40),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.mic_rounded,
                size: 44,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'جارٍ الاستماع ${_reciteMode.isOnline ? 'أون لاين' : 'أوف لاين'}… اقرأ المقطع كاملاً',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFFD32F2F),
            ),
          ),
          if (_reciteHeard.isNotEmpty || _reciteFinals.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5D4A3)),
              ),
              child: Text(
                _reciteFinals.isEmpty
                    ? _reciteHeard
                    : '$_reciteFinals $_reciteHeard'.trim(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Uthmani',
                  fontSize: 16,
                  height: 1.8,
                  color: Color(0xFF1B2E24),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.stop_rounded),
            label: const Text(
              'إيقاف وإظهار النتيجة',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD32F2F),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _stopRecitation,
          ),
        ],

        // نتيجة التسميع
        if (alignment != null && accuracy != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: accuracy >= 0.8
                  ? const Color(0xFFE8F5E9)
                  : const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accuracy >= 0.8
                    ? const Color(0xFF2E7D32)
                    : const Color(0xFFD32F2F),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'دقتك: ${toArabicDigits((accuracy * 100).toInt())}%',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: accuracy >= 0.8
                        ? const Color(0xFF1B5E20)
                        : const Color(0xFFB71C1C),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'صحيحة: ${toArabicDigits(alignment.correctCount)} · متخطاة: ${toArabicDigits(alignment.skippedCount)} · مبدّلة: ${toArabicDigits(alignment.substitutedCount)}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF1B2E24),
                  ),
                ),
                const SizedBox(height: 10),
                _buildReciteWordChips(),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // تقييم ذاتي
        if (_reciteSelfAssessed) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF7EE),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5D4A3)),
            ),
            child: const Text(
              'قيّمت إجابتك بنفسك — راجع المقطع أدناه ثم انتقل للسؤال التالي.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Color(0xFF8C6D37)),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // أظهر المقطع (بعد المحاولة)
        if (_answered && !_reciteRevealed) ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.visibility_rounded),
            label: const Text(
              'أظهر المقطع',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF0B3D2E)),
              foregroundColor: const Color(0xFF0B3D2E),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => setState(() => _reciteRevealed = true),
          ),
        ],
        if (_reciteRevealed) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5D4A3), width: 1.2),
            ),
            child: Column(
              children: [
                for (final ayah in passage) ...[
                  Text(
                    '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Uthmani',
                      fontSize: 20,
                      height: 1.9,
                      color: Color(0xFF1B2E24),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        ],

        // أزرار التقييم الذاتي عند تعذّر الميكروفون
        if (_reciteError != null &&
            !_answered &&
            !_reciteListening &&
            alignment == null &&
            !_reciteSelfAssessed) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _selfAssess(true),
                  child: const Text(
                    'قرأتها صحيحة',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD32F2F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _selfAssess(false),
                  child: const Text(
                    'تعثّرت فيها',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// كلمات المقطع ملوّنة بنتيجة التسميع: صحيحة أخضر، خطأ أحمر،
  /// لم تُقرأ بعد رمادي.
  Widget _buildReciteWordChips() {
    final alignment = _reciteAlignment;
    if (alignment == null) return const SizedBox.shrink();
    final byKey = <String, RecitationWordResult>{};
    for (final r in alignment.results) {
      byKey[r.token.key] = r;
    }
    final processed = alignment.results.length;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < _reciteTokens.length; i++)
          Builder(
            builder: (context) {
              final token = _reciteTokens[i];
              final result = byKey[token.key];
              final Color bg;
              final Color fg;
              if (result == null) {
                bg = Colors.grey.shade200;
                fg = Colors.grey.shade700;
              } else if (result.isCorrect) {
                bg = const Color(0xFFC8E6C9);
                fg = const Color(0xFF1B5E20);
              } else {
                bg = const Color(0xFFFFCDD2);
                fg = const Color(0xFFB71C1C);
              }
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  token.rawWord,
                  style: TextStyle(
                    fontFamily: 'Uthmani',
                    fontSize: 15,
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            },
          ),
        if (processed < _reciteTokens.length)
          Text(
            '… (لم تُكمل إلى نهاية المقطع)',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
      ],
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
        trailingIcon = const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFF2E7D32),
        );
      } else if (index == _selectedOptionIndex) {
        borderColor = const Color(0xFFD32F2F);
        bgColor = const Color(0xFFFFEBEE);
        textColor = const Color(0xFFB71C1C);
        trailingIcon = const Icon(
          Icons.cancel_rounded,
          color: Color(0xFFD32F2F),
        );
      }
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: borderColor,
          width:
              _answered && (option.isCorrect || index == _selectedOptionIndex)
              ? 1.8
              : 1.0,
        ),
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
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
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
    final percent = total == 0 ? 0 : ((_score / total) * 100).toInt();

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
                  icon: const Icon(
                    Icons.bookmark_add_rounded,
                    size: 16,
                    color: Color(0xFFD32F2F),
                  ),
                  label: const Text(
                    'حفظها في «أخطائي»',
                    style: TextStyle(
                      color: Color(0xFFD32F2F),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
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
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B3D2E),
                          ),
                        ),
                        Text(
                          q.type.title,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF8C6D37),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      q.explanation ?? q.prompt,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black87,
                        height: 1.4,
                      ),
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
            label: const Text(
              'إعادة اختبار جديد',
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
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF0B3D2E)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(context); // pop quiz
              Navigator.pop(context); // pop setup
            },
            child: const Text(
              'العودة لقسم الحفظ والمراجعة',
              style: TextStyle(color: Color(0xFF0B3D2E)),
            ),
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
        wordText: q.prompt.length > 25
            ? '${q.prompt.substring(0, 25)}...'
            : q.prompt,
        timestamp: DateTime.now(),
      );
      await MistakesStore.instance.addMistake(mistake);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم حفظ الأسئلة المتعثرة في سجل «أخطائي» بنجاح لمراجعتها.',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }
}
