import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../../core/services/app_audio_service.dart';
import '../../data/prayer_learning_data.dart';

/// ملف التعليق الصوتي لكل خطوة (مضمّن في التطبيق، أوفلاين).
String prayerNarrationAsset(String stepId) =>
    'assets/audio/prayer_narration_$stepId.mp3';

/// أيقونة ثابتة تمثّل وضعية الخطوة — رسم هادئ بلا حركة وبلا دوران.
IconData prayerStepIcon(PrayerStep step) {
  switch (step.id) {
    case 'takbir':
      return Icons.accessibility_new_rounded;
    case 'folded-hands':
      return Icons.front_hand_rounded;
    case 'fatiha':
      return Icons.menu_book_rounded;
    case 'ruku-bend':
    case 'ruku-hands':
    case 'ruku-stillness':
      return Icons.arrow_downward_rounded;
    case 'sujud-descent':
    case 'sujud':
    case 'sujud-2':
      return Icons.self_improvement_rounded;
    case 'sit-between':
    case 'tashahhud':
      return Icons.event_seat_rounded;
    case 'salam':
      return Icons.check_circle_rounded;
    default:
      return Icons.person_rounded;
  }
}

/// رسم ثابت هادئ لخطوة واحدة من الدرس: بطاقة سجادة بأيقونة الوضعية
/// وشارة الخطوة — بلا حركة وبلا دوران وبلا تكبير وبلا رسم متحرك.
class PrayerStepIllustration extends StatelessWidget {
  const PrayerStepIllustration({
    super.key,
    required this.step,
    required this.index,
  });

  final PrayerStep step;
  final int index;

  bool get _isSujud =>
      step.id == 'sujud' || step.id == 'sujud-2';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFD4AF37) : const Color(0xFFC59B27);
    return Container(
      height: 260,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: isDark ? const Color(0xFF0D2B1E) : const Color(0xFFFBF9F4),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // سجادة الصلاة: إطار ثابت بلا حركة.
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.55), width: 2),
                color: accent.withValues(alpha: 0.08),
              ),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                ),
                child: Icon(
                  prayerStepIcon(step),
                  size: 52,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                step.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Amiri',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${step.group} • الركعة ${step.rakah}',
                style: const TextStyle(fontSize: 13),
              ),
              if (_isSujud) ...[
                const SizedBox(height: 10),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    'الأعضاء السبعة في السجود: الجبهة والأنف، الكفان، الركبتان، أطراف القدمين',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'الخطوة ${index + 1} من ${prayerSteps.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// مشغّل خطوات الدرس الثابت: تنقّل بين الخطوات، تشغيل تلقائي
/// (تقديم الخطوات مع التعليق الصوتي)، سرعة، تقدّم، وتعليق صوتي
/// مع كتم وإعادة — والرسم نفسه ثابت لا يتحرك أبداً.
class PrayerStepPlayer extends StatefulWidget {
  const PrayerStepPlayer({
    super.key,
    required this.onStepChanged,
    this.initialStep = 0,
  });

  final ValueChanged<int> onStepChanged;
  final int initialStep;

  @override
  State<PrayerStepPlayer> createState() => _PrayerStepPlayerState();
}

class _PrayerStepPlayerState extends State<PrayerStepPlayer> {
  static const List<double> speeds = <double>[0.5, 1, 1.5, 2];

  late int _index;
  bool _playing = false;
  bool _loop = false;
  bool _completed = false;
  bool _narrationEnabled = true;
  bool _muted = false;
  double _speed = 1;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.initialStep.clamp(0, prayerSteps.length - 1);
  }

  @override
  void dispose() {
    _generation++;
    if (AppAudioService.instance.activeContext == 'prayer_learning') {
      unawaited(AppAudioService.instance.stop());
    }
    super.dispose();
  }

  PrayerStep get _step => prayerSteps[_index];

  Future<void> _playNarration() async {
    if (!_narrationEnabled || _muted) return;
    try {
      await AppAudioService.instance.playSource(
        AudioSource.asset(prayerNarrationAsset(_step.id)),
        contextId: 'prayer_learning',
      );
    } catch (e) {
      debugPrint('[PrayerStepPlayer] narration failed for ${_step.id}: $e');
    }
  }

  void _scheduleAdvance() {
    if (!_playing) return;
    final gen = ++_generation;
    final dwell = Duration(
      milliseconds: (_step.holdSeconds * 1000 / _speed).round(),
    );
    Future.delayed(dwell, () {
      if (!mounted || gen != _generation || !_playing) return;
      if (_index >= prayerSteps.length - 1) {
        if (_loop) {
          _goTo(0);
        } else {
          setState(() {
            _playing = false;
            _completed = true;
          });
        }
        return;
      }
      _goTo(_index + 1);
    });
  }

  void _goTo(int index) {
    final target = index.clamp(0, prayerSteps.length - 1);
    _generation++;
    setState(() {
      _index = target;
      _completed = false;
    });
    widget.onStepChanged(target);
    unawaited(_playNarration());
  }

  void _togglePlay() {
    setState(() {
      _playing = !_playing;
      if (_playing) {
        if (_completed || _index >= prayerSteps.length - 1) {
          _completed = false;
          _goTo(0);
          return;
        }
        unawaited(_playNarration());
        _scheduleAdvance();
      } else {
        _generation++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFD4AF37) : const Color(0xFFC59B27);
    final progress = (_index + 1) / prayerSteps.length;

    return Column(
      children: [
        PrayerStepIllustration(step: _step, index: _index),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.play_arrow_rounded, size: 18),
            Expanded(
              child: Slider(
                value: progress.clamp(0.0, 1.0),
                onChanged: (value) {
                  final target = (value * prayerSteps.length)
                      .floor()
                      .clamp(0, prayerSteps.length - 1);
                  _goTo(target);
                },
              ),
            ),
            Text(
              '${((_index + 1) / prayerSteps.length * 100).round()}٪',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < prayerSteps.length; i++)
                GestureDetector(
                  onTap: () => _goTo(i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 26 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? accent
                          : accent.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              tooltip: 'الخطوة السابقة',
              onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _togglePlay,
              icon: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(_playing ? 'إيقاف مؤقت' : 'تشغيل تلقائي'),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'الخطوة التالية',
              onPressed: _index < prayerSteps.length - 1
                  ? () => _goTo(_index + 1)
                  : null,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: _loop ? 'إيقاف التكرار' : 'تكرار تلقائي',
              onPressed: () => setState(() => _loop = !_loop),
              icon: Icon(
                Icons.repeat_rounded,
                color: _loop ? accent : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            const Text('السرعة:', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final s in speeds)
              ChoiceChip(
                label: Text('$s×'),
                selected: _speed == s,
                onSelected: (_) => setState(() => _speed = s),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () {
                setState(() => _narrationEnabled = !_narrationEnabled);
                if (!_narrationEnabled &&
                    AppAudioService.instance.activeContext == 'prayer_learning') {
                  unawaited(AppAudioService.instance.stop());
                } else if (_narrationEnabled) {
                  unawaited(_playNarration());
                }
              },
              icon: Icon(_narrationEnabled
                  ? Icons.record_voice_over_rounded
                  : Icons.voice_over_off_rounded),
              label: Text(_narrationEnabled
                  ? 'التعليق الصوتي: يعمل'
                  : 'التعليق الصوتي: متوقف'),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: _muted ? 'إلغاء الكتم' : 'كتم الصوت',
              onPressed: () {
                setState(() => _muted = !_muted);
                if (_muted &&
                    AppAudioService.instance.activeContext == 'prayer_learning') {
                  unawaited(AppAudioService.instance.stop());
                }
              },
              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'إعادة التعليق لهذه الخطوة',
              onPressed: _playNarration,
              icon: const Icon(Icons.replay_rounded),
            ),
          ],
        ),
        if (_completed) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                const Icon(Icons.check_circle_rounded, size: 40),
                const SizedBox(height: 8),
                const Text(
                  'أحسنت! أكملت الدرس كاملاً',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _goTo(0),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('إعادة الدرس'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 6),
        const Text(
          'اضغط «الخطوة التالية» للانتقال للخطوة التالية • أو اضغط أي نقطة للقفز إليها',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
