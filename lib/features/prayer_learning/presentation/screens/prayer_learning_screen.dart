import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/prayer_learning_data.dart';
import '../widgets/prayer_figure_3d.dart';

/// شاشة «تعلّم الصلاة»: أركان الصلاة وعرض متحرك تفاعلي لخطواتها.
///
/// الدرس يعلّم صلاة من ركعتين (مثل الفجر) في 15 خطوة، ويعمل
/// أوفلاين بالكامل. كل ركن في القائمة يقفز بالعرض المتحرك إلى
/// خطوته مباشرة.
class PrayerLearningScreen extends StatefulWidget {
  const PrayerLearningScreen({super.key});

  @override
  State<PrayerLearningScreen> createState() => _PrayerLearningScreenState();
}

class _PrayerLearningScreenState extends State<PrayerLearningScreen>
    with SingleTickerProviderStateMixin {
  static const Map<String, String> _summaryStepIds = <String, String>{
    'التكبير': 'takbir',
    'الفاتحة وسورة': 'fatiha',
    'الركوع': 'ruku-hands',
    'الاعتدال': 'standing-after-ruku',
    'السجود': 'sujud',
    'الجلوس': 'sit-between',
    'السجدة الثانية': 'sujud-2',
    'التشهد': 'tashahhud',
    'التسليم': 'salam',
  };

  late final TabController _tabController;
  int _currentStep = 0;
  int _stageKey = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _jumpToStep(String stepId) {
    final index = prayerSteps.indexWhere((s) => s.id == stepId);
    if (index < 0) return;
    setState(() {
      _currentStep = index;
      _stageKey++;
    });
    _tabController.animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldCol =
        isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold;
    final step = prayerSteps[_currentStep];

    return Scaffold(
      appBar: AppBar(
        title: const Text('تعلّم الصلاة'),
        actions: const [ThemeToggleButton()],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.play_circle_outline_rounded), text: 'العرض المتحرك'),
            Tab(icon: Icon(Icons.format_list_numbered_rounded), text: 'الأركان'),
            Tab(icon: Icon(Icons.checklist_rounded), text: 'قبل الصلاة والأخطاء'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPlayerTab(context, step, goldCol, isDark),
          _buildPillarsTab(context, goldCol, isDark),
          _buildPreparationTab(context, goldCol, isDark),
        ],
      ),
    );
  }

  Widget _buildPlayerTab(
    BuildContext context,
    PrayerStep step,
    Color goldCol,
    bool isDark,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: goldCol.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: goldCol.withValues(alpha: 0.4)),
          ),
          child: const Text(
            'درس صلاة من ركعتين (مثل صلاة الفجر) في 15 خطوة: شاهد الشخصية '
            'ثلاثية الأبعاد تتحرك، ودوّرها بإصبعك، واسمع التعليق الصوتي لكل '
            'خطوة، أو شغّل العرض التلقائي.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        PrayerFigure3DStage(
          key: ValueKey<int>(_stageKey),
          initialStep: _currentStep,
          onStepChanged: (index) {
            if (mounted && index != _currentStep) {
              setState(() => _currentStep = index);
            }
          },
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: goldCol.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: goldCol.withValues(alpha: 0.3)),
          ),
          child: const Text(
            'عن الشخصية: نموذج ثلاثي الأبعاد منخفض التفاصيل مبني داخل '
            'التطبيق بأسلوب نموذج «Muslim Prayer» للفنان Athari.Ayie على '
            'Sketchfab (ترخيص CC-BY 4.0). الملف الأصلي للنموذج غير مدمج '
            'لأن تنزيله من Sketchfab يتطلب إنشاء حساب مجاني ثم تنزيله من '
            'صفحة النموذج، ولا يوجد رابط تنزيل مباشر عام.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.6),
          ),
        ),
        const SizedBox(height: 16),
        // بطاقة الخطوة الحالية (تتبدل بحركة)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: Column(
            key: ValueKey<String>(step.id),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      step.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Amiri',
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(step.pillar),
                    backgroundColor: goldCol.withValues(alpha: 0.18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                step.description,
                style: const TextStyle(fontSize: 16, height: 1.7),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark
                      ? AndalusianPalette.darkSurface
                      : AndalusianPalette.lightSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: goldCol.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ما يُقال في هذه الخطوة',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      step.dhikr,
                      style: const TextStyle(
                        fontSize: 17,
                        height: 1.8,
                        fontFamily: 'Amiri',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (step.highlights.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in step.highlights)
                      Chip(
                        avatar: const Icon(Icons.visibility_rounded, size: 16),
                        label: Text(h),
                      ),
                  ],
                ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        step.tip,
                        style: const TextStyle(height: 1.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'الصلاة في سطر واحد — اضغط أي نقطة للقفز إليها',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in _summaryStepIds.entries)
              ActionChip(
                label: Text(entry.key),
                onPressed: () => _jumpToStep(entry.value),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPillarsTab(BuildContext context, Color goldCol, bool isDark) {
    return ListView(
      key: const ValueKey('pillars-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: goldCol.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: goldCol.withValues(alpha: 0.4)),
          ),
          child: const Text(
            'أركان الصلاة: أجزاء لا تصح الصلاة بدونها إذا تُركت عمداً أو سهواً. '
            'اضغط «شاهد الحركة» لأي ركن لترى كيف يؤدى.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        for (final pillar in prayerPillars)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: goldCol,
                foregroundColor: Colors.white,
                child: Text(
                  '${pillar.number}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(
                pillar.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                pillar.explanation,
                style: const TextStyle(height: 1.6),
              ),
              trailing: TextButton.icon(
                onPressed: () => _jumpToStep(pillar.stepId),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('شاهد الحركة'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreparationTab(BuildContext context, Color goldCol, bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'ستة أمور قبل الصلاة',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < prePrayerItems.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: goldCol.withValues(alpha: 0.2),
                foregroundColor: goldCol,
                child: Text('${i + 1}'),
              ),
              title: Text(
                prePrayerItems[i].title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                prePrayerItems[i].detail,
                style: const TextStyle(height: 1.6),
              ),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'أخطاء شائعة وتصحيحها',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        const SizedBox(height: 8),
        for (final mistake in prayerMistakes)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.red,
              ),
              title: Text(
                mistake.mistake,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                mistake.correction,
                style: const TextStyle(height: 1.6),
              ),
            ),
          ),
      ],
    );
  }
}
