import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/data/arabic_normalizer.dart';
import 'package:miqat/features/hifz/data/voice_ayah_search_service.dart';

/// Module 4: البحث عن الآية بالصوت (Voice Ayah Search)
/// Animated Bottom Sheet that listens via SpeechToText, displays live transcription,
/// and dynamically matches against local Quran verses using ArabicNormalizer.
class VoiceSearchBottomSheet extends StatefulWidget {
  const VoiceSearchBottomSheet({super.key, required this.quranData});

  final QuranData quranData;

  static void show(BuildContext context, QuranData quranData) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VoiceSearchBottomSheet(quranData: quranData),
    );
  }

  @override
  State<VoiceSearchBottomSheet> createState() => _VoiceSearchBottomSheetState();
}

class _VoiceSearchBottomSheetState extends State<VoiceSearchBottomSheet>
    with SingleTickerProviderStateMixin {
  late stt.SpeechToText _speech;
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  bool _isInitialized = false;
  bool _isListening = false;
  // التعرف الصوتي على الجهاز (أوفلاين): مثل شاشة التسميع تماماً.
  // يُطلب onDevice: true عند الاستماع، مع اللغة ar_SA.
  // إن لم يدعم الجهاز التعرف دون نت، يبقى البحث اليدوي بديلاً أوفلاين.
  String _localeId = 'ar_SA';
  String _wordsSpoken = '';
  String? _errorMessage;
  List<Ayah> _matchedAyahs = [];
  List<VoiceAyahSearchHit> _matchedHits = [];

  final TextEditingController _manualSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    _initAndStartListening();
  }

  @override
  void dispose() {
    _animController.dispose();
    _speech.stop();
    _manualSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndStartListening() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (mounted) {
            setState(() {
              _isListening = (status == 'listening');
            });
          }
        },
        onError: (errorNotification) {
          if (mounted) {
            setState(() {
              _errorMessage = 'ملاحظة: التعرف الصوتي غير متاح حالياً (${errorNotification.errorMsg}). يمكنك كتابة الآية يدوياً.';
              _isListening = false;
            });
          }
        },
      );

      if (mounted) {
        // اختر لغة عربية متوفرة على الجهاز، ويفضّل ar_SA.
        try {
          final locales = await _speech.locales();
          final ar = locales.firstWhere(
            (l) => l.localeId == 'ar_SA',
            orElse: () => locales.firstWhere(
              (l) => l.localeId.startsWith('ar'),
              orElse: () => stt.LocaleName('ar_SA', 'العربية'),
            ),
          );
          _localeId = ar.localeId;
        } catch (_) {
          _localeId = 'ar_SA';
        }
        setState(() {
          _isInitialized = available;
        });

        if (available) {
          _startListening();
        } else {
          setState(() {
            _errorMessage = 'ميزة التعرف الصوتي غير مدعومة على هذا الجهاز، يمكنك استخدام البحث اليدوي أدناه.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'تعذر تشغيل الميكروفون: $e';
        });
      }
    }
  }

  void _startListening() async {
    if (!_isInitialized) return;

    setState(() {
      _errorMessage = null;
      _wordsSpoken = '';
      _matchedAyahs = [];
      _matchedHits = [];
    });

    await _speech.listen(
      onResult: (result) {
        if (mounted) {
          setState(() {
            _wordsSpoken = result.recognizedWords;
          });
          _performSearch(result.recognizedWords);
        }
      },
      listenOptions: stt.SpeechListenOptions(
        listenMode: stt.ListenMode.confirmation,
        localeId: _localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
        partialResults: true,
        cancelOnError: false,
        // طلب صريح: تعرف على الجهاز دون نت، مثل التسميع.
        // إن لم يدعم الجهاز حزمة العربية دون نت، قد يفشل الاستماع
        // ويبقى البحث اليدوي بالكتابة بديلاً أوفلاين.
        onDevice: true,
      ),
    );
  }

  void _stopListening() async {
    await _speech.stop();
    if (mounted) {
      setState(() => _isListening = false);
    }
  }

  void _performSearch(String query) {
    final cleanQuery = ArabicNormalizer.normalize(query);
    if (cleanQuery.length < 2) {
      setState(() => _matchedAyahs = []);
      return;
    }

    // بحث مرتب: العبارة الكاملة أولاً، ثم أعلى تغطية للكلمات.
    final hits = VoiceAyahSearchService.search(widget.quranData, query);
    setState(() {
      _matchedAyahs = hits.map((h) => h.ayah).toList();
      _matchedHits = hits;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.85,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: const BoxDecoration(
          color: Color(0xFFFDFBF7),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              width: 44,
              height: 4.5,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFC5A059).withAlpha(120),
                borderRadius: BorderRadius.circular(3),
              ),
            ),

            // Header Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B3D2E).withAlpha(20),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.mic_rounded, color: Color(0xFF0B3D2E), size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'البحث عن الآية بالصوت',
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.black54),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),

            const Divider(color: Color(0xFFE5D4A3)),

            // Animated Microphone / Status
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _isListening ? _stopListening : _startListening,
                    child: AnimatedBuilder(
                      animation: _scaleAnimation,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _isListening ? _scaleAnimation.value : 1.0,
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: _isListening
                                    ? [const Color(0xFFD32F2F), const Color(0xFFE53935)]
                                    : [const Color(0xFF0B3D2E), const Color(0xFF144D3B)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (_isListening ? Colors.red : const Color(0xFF0B3D2E)).withAlpha(80),
                                  blurRadius: _isListening ? 16 : 8,
                                  spreadRadius: _isListening ? 4 : 0,
                                ),
                              ],
                            ),
                            child: Icon(
                              _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                              color: Colors.white,
                              size: 36,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _isListening ? 'جاري الاستماع على الجهاز (أوفلاين)... انطق جزءاً من الآية' : 'اضغط على الميكروفون لبدء النطق',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _isListening ? const Color(0xFFD32F2F) : const Color(0xFF0B3D2E),
                    ),
                  ),
                ],
              ),
            ),

            // Fallback message or recognized words banner
            if (_errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFB74D)),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFE65100)),
                ),
              ),

            // Live Recognized Words Display
            if (_wordsSpoken.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5D4A3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.record_voice_over_rounded, size: 18, color: Color(0xFF8C6D37)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'النص المنطوق: "$_wordsSpoken"',
                        style: const TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B3D2E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Manual Search Fallback Bar
            TextField(
              controller: _manualSearchCtrl,
              decoration: InputDecoration(
                hintText: 'أو اكتب نص الآية هنا للبحث الفوري...',
                prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF0B3D2E)),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5D4A3)),
                ),
              ),
              onChanged: (val) {
                _performSearch(val);
              },
            ),

            const SizedBox(height: 12),

            // Search Results Count
            Row(
              children: [
                Text(
                  'النتائج المطابقة: (${toArabicDigits(_matchedAyahs.length)})',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0B3D2E)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Search Results List
            Expanded(
              child: _matchedAyahs.isEmpty
                  ? Center(
                      child: Text(
                        _wordsSpoken.isEmpty && _manualSearchCtrl.text.isEmpty
                            ? 'انطق أو اكتب للبحث في جميع آيات القرآن'
                            : 'لم يتم العثور على آية مطابقة',
                        style: const TextStyle(color: Colors.black45),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _matchedAyahs.length,
                      itemBuilder: (context, index) {
                        final ayah = _matchedAyahs[index];
                        final surah = widget.quranData.surah(ayah.surahNumber);
                        final hit = index < _matchedHits.length
                            ? _matchedHits[index]
                            : null;

                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: Color(0xFFE5D4A3)),
                          ),
                          color: Colors.white,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            title: Text(
                              '${ayah.text} ﴿${toArabicDigits(ayah.numberInSurah)}﴾',
                              style: const TextStyle(
                                fontFamily: 'Uthmani',
                                fontSize: 16,
                                color: Color(0xFF1B2E24),
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                hit?.mushafPosition ??
                                    '${surah.name} · الآية ${toArabicDigits(ayah.numberInSurah)} · صفحة ${toArabicDigits(ayah.page)}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF8C6D37), fontWeight: FontWeight.w600),
                              ),
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.black26),
                            onTap: () {
                              Navigator.pop(context); // Close bottom sheet
                              context.push('/quran/page/${ayah.page}');
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
