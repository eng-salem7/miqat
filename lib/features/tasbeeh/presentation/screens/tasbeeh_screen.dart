import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../adhkar/data/adhkar_data.dart';
import '../../../quran/domain/quran_text.dart';
import '../providers/tasbeeh_providers.dart';

class TasbeehScreen extends ConsumerWidget {
  const TasbeehScreen({super.key});

  static const int _milestoneStep = 33;
  static const int _finalMilestone = 100;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(tasbeehCountProvider);
    final selected = ref.watch(tasbeehSelectedProvider);
    final dhikr = adhkarList[selected];

    return Scaffold(
      appBar: AppBar(
        title: const Text('المسبحة الإلكترونية'),
        actions: const [ThemeToggleButton()],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableHeight = constraints.maxHeight;
            final buttonSize = (availableHeight * 0.30).clamp(130.0, 220.0);

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      DropdownButton<int>(
                        value: selected,
                        isExpanded: true,
                        items: [
                          for (var i = 0; i < adhkarList.length; i++)
                            DropdownMenuItem(value: i, child: Text(adhkarList[i].label)),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          ref.read(tasbeehSelectedProvider.notifier).state = value;
                          ref.read(tasbeehCountProvider.notifier).state = 0;
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        dhikr.text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 18, height: 1.6),
                      ),
                      const Spacer(),
                      const SizedBox(height: 8),
                      FittedBox(
                        child: Text(
                          toArabicDigits(count),
                          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0B3D2E),
                              ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: buttonSize,
                        height: buttonSize,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            backgroundColor: const Color(0xFF0B3D2E),
                          ),
                          onPressed: () => _increment(ref),
                          child: const Text(
                            'سبّح',
                            style: TextStyle(
                              fontSize: 22,
                              color: Color(0xFFC5A059),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () => ref.read(tasbeehCountProvider.notifier).state = 0,
                        icon: const Icon(Icons.refresh),
                        label: const Text('تصفير'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _increment(WidgetRef ref) {
    final next = ref.read(tasbeehCountProvider) + 1;
    ref.read(tasbeehCountProvider.notifier).state = next;

    // Stronger haptic at every 33 and at 100. Light tap otherwise.
    if (next % _milestoneStep == 0 || next == _finalMilestone) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }
}
