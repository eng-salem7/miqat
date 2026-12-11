import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/hifz/data/arabic_normalizer.dart';
import 'package:miqat/features/hifz/data/tasmee_listener.dart';
import 'package:miqat/features/hifz/data/tasmee_speech.dart';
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
  late final TasmeeListener _listener;
  StreamSubscription<TasmeeListenerState>? _listenerStateSubscription;
  StreamSubscription<TasmeeListenResult>? _listenerResultSubscription;
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  bool _isListening = false;
  // حارس بدء: _startListening بلا حارس كان يقبل ضغطتين أثناء
  // البدء فيبدأ جلستين متزامنتين.
  bool _isStarting = false;
  // التعرف الصوتي: الوضع التلقائي مثل التسميع — دون نت إن كانت
  // الحزمة العربية مثبّتة، وإلا أونلاين عند وجود إنترنت. كان
  // onDevice: true دائماً فيفشل البحث أونلاين وأوفلاين معاً عند
  // غياب الحزمة.
  bool? _listeningOnDevice;
  String _wordsSpoken = '';
  String? _errorMessage;
  List<Ayah> _matchedAyahs = [];
  List<VoiceAyahSearchHit> _matchedHits = [];

  final TextEditingController _manualSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _listener = TasmeeListener(
      recognizer: SpeechToTextRecognizer(),
      continuous: false,
    );
    _listenerStateSubscription = _listener.states.listen((state) {
      if (!mounted) return;
      setState(() {
        _isListening = state == TasmeeListenerState.listening;
      });
      if (state == TasmeeListenerState.error && mounted) {
        setState(() {
          _errorMessage =
              '${_listener.lastErrorMessage ?? 'تعذّر التعرف الصوتي — أعد المحاولة.'} أو اكتب نص الآية يدوياً.';
        });
      }
    });
    _listenerResultSubscription = _listener.results.listen((result) {
      if (!mounted) return;
      setState(() {
        _wordsSpoken = result.text;
      });
      _performSearch(result.text);
    });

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
    _listenerStateSubscription?.cancel();
    _listenerResultSubscription?.cancel();
    unawaited(_listener.stop());
    _listener.dispose();
    _manualSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndStartListening() async {
    // إذن الميكروفون أولاً: speech_to_text لا يطلبه بنفسه، فكان
    // البحث الصوتي يفشل على الأجهزة الجديدة دون رسالة واضحة.
    final micStatus = await Permission.microphone.request();
    if (micStatus.isDenied ||
        micStatus.isPermanentlyDenied ||
        micStatus.isRestricted) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'إذن الميكروفون مرفوض — امنحه من إعدادات التطبيق ليعمل البحث الصوتي، أو اكتب نص الآية يدوياً أدناه.';
        });
      }
      return;
    }
    await _startListening();
  }

  Future<void> _startListening() async {
    if (_isStarting || _isListening) return;
    _isStarting = true;
    try {
      setState(() {
        _errorMessage = null;
        _wordsSpoken = '';
        _matchedAyahs = [];
        _matchedHits = [];
      });

      final initFailure = await _listener.ensureInitialized();
      if (!mounted) return;
      if (initFailure != null) {
        setState(() {
          _errorMessage = '${initFailure.message} أو اكتب نص الآية يدوياً.';
        });
        return;
      }

      // اختر لغة عربية متوفرة على الجهاز، ويفضّل ar_SA.
      final locales = await _listener.availableLocales();
      final localeId = TasmeeSpeech.pickArabicLocale(
        locales.map((l) => l.localeId),
      );
      if (localeId == null) {
        setState(() {
          _errorMessage =
              'لا توجد لغة عربية في التعرف الصوتي على هذا الجهاز — أضف العربية من إعدادات النظام، أو اكتب نص الآية يدوياً.';
        });
        return;
      }

      // الوضع التلقائي: دون نت إن كانت العربية متاحة على الجهاز،
      // وإلا أونلاين عند وجود إنترنت.
      final online = await TasmeeSpeech.hasInternet();
      final onDevice = TasmeeSpeech.resolveOnDevice(
        mode: TasmeeSpeechMode.auto,
        offlinePackAvailable: true,
        onlineAvailable: online,
      );
      _listeningOnDevice = onDevice;

      var failure = await _listener.startListening(
        localeId: localeId,
        onDevice: onDevice,
        listenMode: TasmeeListenMode.confirmation,
        pauseFor: const Duration(seconds: 8),
        listenFor: const Duration(seconds: 60),
      );
      // مزدوج: فشل الوضع المفضل → جرّب الوضع الآخر مرة واحدة.
      if (failure != null &&
          TasmeeSpeech.shouldFallback(
            mode: TasmeeSpeechMode.auto,
            triedOnDevice: onDevice,
            failure: failure,
            onlineAvailable: online,
          )) {
        final secondFailure = await _listener.startListening(
          localeId: localeId,
          onDevice: !onDevice,
          listenMode: TasmeeListenMode.confirmation,
          pauseFor: const Duration(seconds: 8),
          listenFor: const Duration(seconds: 60),
        );
        if (secondFailure != null) {
          failure = TasmeeStartFailure.dualModeFailed;
        } else {
          failure = null;
          _listeningOnDevice = !onDevice;
        }
      }
      if (failure != null && mounted) {
        final reported = TasmeeSpeech.maybeDualFailure(
          mode: TasmeeSpeechMode.auto,
          triedOnDevice: onDevice,
          failure: failure,
          onlineAvailable: online,
        );
        setState(() {
          _errorMessage = '${reported.message} أو اكتب نص الآية يدوياً.';
          _isListening = false;
        });
      }
    } finally {
      _isStarting = false;
    }
  }

  void _stopListening() async {
    await _listener.stop();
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
                    onTap: _isListening ? _stopListening : _initAndStartListening,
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
                    _isListening
                        ? (_listeningOnDevice == false
                            ? 'جاري الاستماع أونلاين... انطق جزءاً من الآية'
                            : 'جاري الاستماع على الجهاز (أوفلاين)... انطق جزءاً من الآية')
                        : 'اضغط على الميكروفون لبدء النطق',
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
                          fontFamily: 'Uthmani',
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
                              '${ayah.text} ${ayahEndMarker(ayah.numberInSurah)}',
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
