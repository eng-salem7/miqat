import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/core/services/notification_service.dart';
import 'package:miqat/features/hifz/data/daily_review_store.dart';
import 'package:miqat/features/hifz/data/hifz_activity_store.dart';
import 'package:miqat/features/hifz/data/memorization_store.dart';
import 'package:miqat/features/hifz/data/mistakes_store.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';
import '../widgets/voice_search_bottom_sheet.dart';
import 'hifz_quiz_setup_screen.dart';
import 'memorization_map_screen.dart';
import 'mistakes_log_screen.dart';

/// Main Hub for Quran Memorization & Revision (الحفظ والمراجعة).
/// Inspired by Misbar Al-Quran, integrating 4 modular tools.
class HifzHubScreen extends ConsumerStatefulWidget {
  const HifzHubScreen({super.key});

  @override
  ConsumerState<HifzHubScreen> createState() => _HifzHubScreenState();
}

class _HifzHubScreenState extends ConsumerState<HifzHubScreen> {
  final MemorizationStore _memStore = MemorizationStore.instance;
  final MistakesStore _mistakesStore = MistakesStore.instance;
  final HifzActivityStore _activityStore = HifzActivityStore.instance;

  Map<int, MemorizationStatus> _statuses = {};
  int _mistakesCount = 0;
  int _dueMistakesCount = 0;
  List<HifzMistake> _dueMistakes = [];
  int _upcomingMistakesCount = 0;
  bool _reviewReminderEnabled = false;
  HifzActivityStats? _activityStats;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
    _memStore.changeNotifier.addListener(_loadData);
    _mistakesStore.countNotifier.addListener(_loadMistakesCount);
    _activityStore.changeNotifier.addListener(_loadData);
  }

  @override
  void dispose() {
    _memStore.changeNotifier.removeListener(_loadData);
    _mistakesStore.countNotifier.removeListener(_loadMistakesCount);
    _activityStore.changeNotifier.removeListener(_loadData);
    super.dispose();
  }

  Future<void> _loadData() async {
    final map = await _memStore.getAllStatuses();
    final allMistakes = await _mistakesStore.getMistakes();
    final due = await _mistakesStore.dueMistakes();
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    var upcoming = 0;
    for (final m in allMistakes) {
      final next = m.nextReviewAt;
      if (m.consecutiveCorrect < 3 &&
          next != null &&
          DateTime(next.year, next.month, next.day).isAfter(todayDay)) {
        upcoming++;
      }
    }
    final activity = await _activityStore.getStats();
    final reminderEnabled =
        await DailyReviewStore.instance.reviewReminderEnabled();
    if (mounted) {
      setState(() {
        _statuses = map;
        _mistakesCount = allMistakes.length;
        _dueMistakes = due;
        _dueMistakesCount = due.length;
        _upcomingMistakesCount = upcoming;
        _activityStats = activity;
        _reviewReminderEnabled = reminderEnabled;
        _isLoading = false;
      });
    }
  }

  void _loadMistakesCount() {
    if (mounted) {
      setState(() {
        _mistakesCount = _mistakesStore.countNotifier.value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _memStore.calculateStats(_statuses);
    final int mastered = stats['mastered'] as int? ?? 0;
    final int reviewing = stats['reviewing'] as int? ?? 0;
    final int unmemorized = stats['unmemorized'] as int? ?? 114;
    final double percent = stats['percent'] as double? ?? 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('الحفظ والمراجعة'),
        ),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'خريطة الحفظ',
            icon: const Icon(Icons.map_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MemorizationMapScreen()),
              );
            },
          ),
          const ThemeToggleButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E)))
          : RefreshIndicator(
              color: const Color(0xFF0B3D2E),
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Overview Hero Card
                    _buildOverviewCard(mastered, reviewing, unmemorized, percent),

                    const SizedBox(height: 16),

                    // تقويم الالتزام (streak) + الهدف اليومي
                    _buildStreakCard(),

                    const SizedBox(height: 16),

                    // تذكير المراجعة الذكي (الآيات المستحقة قبل نسيانها)
                    _buildSmartReviewCard(),

                    const SizedBox(height: 16),

                    // Daily Revision Reminder Hadith Banner
                    _buildReminderBanner(),

                    const SizedBox(height: 20),

                    // Section Title
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 18,
                          decoration: BoxDecoration(
                            color: const Color(0xFFC5A059),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'أدوات الحفظ والمراجعة التفاعلية',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B3D2E),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Module 1: Memorization Map Card
                    _buildModuleCard(
                      icon: Icons.map_rounded,
                      iconColor: const Color(0xFF0B3D2E),
                      title: 'خريطة المحفوظ',
                      subtitle: 'متابعة وتحديث حالة حفظ سور القرآن الـ 114 وتحديد المتقن وقيد المراجعة',
                      badgeText: '${percent.toStringAsFixed(1)}% متقن',
                      badgeColor: const Color(0xFF0B3D2E),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MemorizationMapScreen()),
                        );
                      },
                    ),

                    const SizedBox(height: 12),

                    // Module 2: Interactive Recitation & Mistakes Log Card
                    _buildModuleCard(
                      icon: Icons.visibility_off_rounded,
                      iconColor: const Color(0xFFC5A059),
                      title: 'وضع التسميع وسجل «أخطائي»',
                      subtitle: 'إخفاء الآيات واختبار الاستحضار، مع تتبع الكلمات المتعثرة لمعاودتها',
                      badgeText: _mistakesCount > 0 ? '$_mistakesCount أخطاء مسجلة' : 'لا أخطاء',
                      badgeColor: _mistakesCount > 0 ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32),
                      onTap: () {
                        _showRecitationOptionsSheet(context);
                      },
                    ),

                    const SizedBox(height: 12),

                    // Module 3: Quran Quiz Card
                    _buildModuleCard(
                      icon: Icons.quiz_rounded,
                      iconColor: const Color(0xFF1565C0),
                      title: 'اختبر حفظك (مسابقات ذكية)',
                      subtitle: 'توليد أسئلة متعددة الخيارات بدون إنترنت: أكمل الآية، في أي سورة، الكلمة الناقصة',
                      badgeText: 'أوفلاين 100%',
                      badgeColor: const Color(0xFF1565C0),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const HifzQuizSetupScreen()),
                        );
                      },
                    ),

                    const SizedBox(height: 12),

                    // الاختبار اليومي: مراجعة الأخطاء المستحقة بالتكرار المتباعد
                    _buildModuleCard(
                      icon: Icons.calendar_month_rounded,
                      iconColor: const Color(0xFF6A1B9A),
                      title: 'الاختبار اليومي',
                      subtitle: 'مراجعة ذكية للأخطاء المستحقة اليوم: سؤال على آية الخطأ نفسه، ويزول الخطأ بعد 3 إجابات صحيحة متتالية',
                      badgeText: _dueMistakesCount > 0
                          ? '$_dueMistakesCount مستحقة اليوم'
                          : 'لا شيء مستحق',
                      badgeColor: _dueMistakesCount > 0
                          ? const Color(0xFF6A1B9A)
                          : const Color(0xFF2E7D32),
                      onTap: () {
                        context.push('/hifz/daily-review');
                      },
                    ),

                    const SizedBox(height: 12),

                    // Module 4: Voice Ayah Search Card
                    _buildModuleCard(
                      icon: Icons.mic_rounded,
                      iconColor: const Color(0xFF2E7D32),
                      title: 'البحث عن الآية بالصوت',
                      subtitle: 'انطق أي جزء من الآية بالصوت وسيبحث التطبيق فورياً بتطبيع النطق العربي',
                      badgeText: 'بحث صوتي',
                      badgeColor: const Color(0xFF2E7D32),
                      onTap: () {
                        final quranDataAsync = ref.read(quranDataProvider);
                        quranDataAsync.whenData((data) {
                          VoiceSearchBottomSheet.show(context, data);
                        });
                      },
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildOverviewCard(int mastered, int reviewing, int unmemorized, double percent) {
    return Container(
      padding: const EdgeInsets.all(20),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'تقدم الحفظ الكلي',
                    style: TextStyle(
                      color: Color(0xFFECE4D1),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        toArabicDigits(mastered),
                        style: const TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const Text(
                        ' / ١١٤ سورة',
                        style: TextStyle(
                          color: Color(0xFFC5A059),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              // Percentage Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFC5A059).withAlpha(40),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFC5A059), width: 1.2),
                ),
                child: Text(
                  '${toArabicDigits(percent.toInt())}%',
                  style: const TextStyle(
                    color: Color(0xFFF3E5AB),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: percent / 100.0,
              minHeight: 8,
              backgroundColor: Colors.white.withAlpha(30),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFC5A059)),
            ),
          ),

          const SizedBox(height: 16),

          // 3 Columns: Mastered, Reviewing, Unmemorized
          Row(
            children: [
              _buildStatPill('متقن', mastered, const Color(0xFF81C784)),
              const SizedBox(width: 8),
              _buildStatPill('قيد المراجعة', reviewing, const Color(0xFFFFD54F)),
              const SizedBox(width: 8),
              _buildStatPill('غير محفوظ', unmemorized, Colors.white60),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill(String label, int count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              toArabicDigits(count),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  /// تقويم الالتزام: أيام متتالية + إجمالي الأيام + حلقة الهدف
  /// اليومي + شبكة آخر ٢٨ يوماً. الأرقام بالأرقام المشرقية.
  Widget _buildStreakCard() {
    final stats = _activityStats;
    if (stats == null) return const SizedBox.shrink();
    final now = DateTime.now();
    // آخر ٢٨ يوماً: من الأقدم (يمين) إلى اليوم (يسار في RTL).
    final last28 = List.generate(
      28,
      (i) => DateTime(now.year, now.month, now.day - (27 - i)),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5D4A3), width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF6D00).withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: Color(0xFFFF6D00),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'تقويم الالتزام',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B3D2E),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF6D00).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFFFF6D00).withAlpha(50)),
                ),
                child: Text(
                  stats.currentStreak > 0
                      ? '${toArabicDigits(stats.currentStreak)} أيام متتالية'
                      : 'ابدأ التزامك اليوم',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFE65100),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // حلقة الهدف اليومي
              SizedBox(
                width: 72,
                height: 72,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: stats.todayProgress,
                        strokeWidth: 7,
                        backgroundColor: Colors.grey[200],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          stats.goalReached
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFFC5A059),
                        ),
                      ),
                    ),
                    Text(
                      '${toArabicDigits(stats.todayAyahs)}/${toArabicDigits(stats.dailyGoal)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stats.goalReached
                          ? 'أحسنت! حققت هدف اليوم'
                          : 'هدف اليوم: ${toArabicDigits(stats.dailyGoal)} آيات حفظ أو مراجعة',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'أنجزت اليوم ${toArabicDigits(stats.todayAyahs)} آيات · إجمالي أيام الالتزام ${toArabicDigits(stats.totalDays)} يوماً',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF555555),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: _showGoalDialog,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_rounded,
                                size: 15, color: Color(0xFF8C6D37)),
                            SizedBox(width: 4),
                            Text(
                              'تغيير الهدف اليومي',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF8C6D37),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // شبكة آخر ٢٨ يوماً
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              childAspectRatio: 1.4,
            ),
            itemCount: last28.length,
            itemBuilder: (context, index) {
              final day = last28[index];
              final key = HifzActivityStore.dateKey(day);
              final isToday = index == last28.length - 1;
              final active = stats.activeDates.contains(key);
              return Container(
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFFC5A059)
                      : Colors.grey[200],
                  borderRadius: BorderRadius.circular(6),
                  border: isToday && !active
                      ? Border.all(
                          color: const Color(0xFFC5A059), width: 1.5)
                      : null,
                ),
                alignment: Alignment.center,
                child: active
                    ? const Icon(Icons.check_rounded,
                        size: 14, color: Colors.white)
                    : isToday
                        ? Text(
                            toArabicDigits(day.day),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF8C6D37),
                            ),
                          )
                        : null,
              );
            },
          ),
          const SizedBox(height: 6),
          const Text(
            'آخر ٢٨ يوماً — المربع الذهبي يوم حفظت أو راجعت فيه',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Future<void> _showGoalDialog() async {
    final current = await _activityStore.getDailyGoal();
    if (!mounted) return;
    const options = [3, 5, 10, 15, 20];
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'الهدف اليومي (آيات)',
          style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'كم آية تريد أن تحفظ أو تراجع كل يوم؟',
              style: TextStyle(fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((goal) {
                final isSelected = goal == current;
                return ChoiceChip(
                  label: Text('${toArabicDigits(goal)} آيات'),
                  selected: isSelected,
                  selectedColor: const Color(0xFFC5A059).withAlpha(60),
                  onSelected: (_) => Navigator.pop(ctx, goal),
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    if (selected != null) {
      await _activityStore.setDailyGoal(selected);
    }
  }

  /// تذكير المراجعة الذكي: الآيات المستحقة للمراجعة الآن أو قريباً،
  /// مرتبة حسب الأولوية (الأقدم موعداً / الأقرب للنسيان أولاً —
  /// ترتيب [MistakesStore.dueMistakes] نفسه)، مع زر يفتح مراجعتها
  /// مباشرة، ومفتاح اختياري لإشعار يومي الساعة ٨ مساءً.
  Widget _buildSmartReviewCard() {
    final due = _dueMistakes;
    final top = due.length > 3 ? due.sublist(0, 3) : due;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5D4A3), width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6A1B9A).withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.alarm_rounded,
                  color: Color(0xFF6A1B9A),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'تذكير المراجعة الذكي',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B3D2E),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (due.isEmpty
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF6A1B9A))
                      .withAlpha(15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (due.isEmpty
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFF6A1B9A))
                        .withAlpha(50),
                  ),
                ),
                child: Text(
                  due.isEmpty
                      ? 'لا شيء مستحق'
                      : '${toArabicDigits(due.length)} مستحقة الآن',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: due.isEmpty
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFF6A1B9A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (due.isEmpty) ...[
            const Text(
              'ما شاء الله! لا آيات مستحقة للمراجعة الآن — راجع أخطاءك في التسميع وستظهر هنا قبل أن تُنسى.',
              style: TextStyle(fontSize: 13, color: Color(0xFF555555), height: 1.7),
            ),
          ] else ...[
            const Text(
              'هذه الآيات قرب وقت مراجعتها قبل نسيانها — الأقدم أولاً:',
              style: TextStyle(fontSize: 13, color: Color(0xFF555555), height: 1.6),
            ),
            const SizedBox(height: 10),
            for (final mistake in top) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF7EE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5D4A3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.menu_book_rounded,
                        size: 20, color: Color(0xFF6A1B9A)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${mistake.surahName} — الآية ${toArabicDigits(mistake.ayahNumber)}',
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0B3D2E),
                            ),
                          ),
                          Text(
                            'كلمة «${mistake.wordText}» · ${_overdueLabel(mistake)}',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF555555)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (due.length > 3)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'و${toArabicDigits(due.length - 3)} آيات مستحقة أخرى...',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text(
                  'راجع الآن',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A1B9A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => context.push('/hifz/daily-review'),
              ),
            ),
          ],
          if (_upcomingMistakesCount > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${toArabicDigits(_upcomingMistakesCount)} آيات ستعود للمراجعة في الأيام القادمة (تكرار متباعد).',
              style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.6),
            ),
          ],
          const Divider(height: 20),
          Row(
            children: [
              const Icon(Icons.notifications_active_rounded,
                  size: 20, color: Color(0xFF6A1B9A)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'تذكير يومي بالمراجعة الساعة ٨ مساءً',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.bold, height: 1.5),
                ),
              ),
              Switch(
                value: _reviewReminderEnabled,
                activeThumbColor: const Color(0xFF6A1B9A),
                onChanged: _toggleReviewReminder,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _overdueLabel(HifzMistake mistake) {
    final next = mistake.nextReviewAt;
    if (next == null) return 'مستحقة الآن';
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final dueDay = DateTime(next.year, next.month, next.day);
    final days = todayDay.difference(dueDay).inDays;
    if (days <= 0) return 'مستحقة اليوم';
    if (days == 1) return 'مستحقة منذ يوم';
    if (days == 2) return 'مستحقة منذ يومين';
    if (days <= 10) return 'مستحقة منذ ${toArabicDigits(days)} أيام';
    return 'مستحقة منذ ${toArabicDigits(days)} يوماً';
  }

  Future<void> _toggleReviewReminder(bool enabled) async {
    setState(() => _reviewReminderEnabled = enabled);
    await DailyReviewStore.instance.setReviewReminderEnabled(enabled);
    if (enabled) {
      await NotificationService.instance.requestPermission();
      await NotificationService.instance.scheduleDailyReviewReminder();
    } else {
      await NotificationService.instance.cancelDailyReviewReminder();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? 'تم تفعيل التذكير اليومي بالمراجعة الساعة ٨ مساءً'
              : 'تم إيقاف التذكير اليومي بالمراجعة',
          style: const TextStyle(fontFamily: 'Amiri'),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildReminderBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFC5A059).withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC5A059).withAlpha(80)),
      ),
      child: const Row(
        children: [
          Icon(Icons.lightbulb_outline_rounded, color: Color(0xFF8C6D37), size: 24),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'قال رسول الله ﷺ: «تعاهدوا هذا القرآن، فوالذي نفس محمد بيده لهو أشد تفلتا من الإبل في عقلها».',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 14,
                height: 1.6,
                color: Color(0xFF0B3D2E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModuleCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String badgeText,
    required Color badgeColor,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5D4A3), width: 1.0),
      ),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0B3D2E),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeColor.withAlpha(20),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: badgeColor.withAlpha(70)),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF555555),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.black26),
            ],
          ),
        ),
      ),
    );
  }

  void _showRecitationOptionsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: const BoxDecoration(
              color: Color(0xFFFDFBF7),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Text(
                  'وضع التسميع التفاعلي وسجل الأخطاء',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B3D2E),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1565C0).withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.mic_rounded, color: Color(0xFF1565C0)),
                  ),
                  title: const Text('التسميع بالصوت (سورة / جزء)', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('اختر النطاق وسمّع، والآيات تظهر كلمة كلمة مع قراءتك'),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/hifz/tasmee');
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B3D2E).withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.menu_book_rounded, color: Color(0xFF0B3D2E)),
                  ),
                  title: const Text('فتح المصحف في «وضع التسميع»', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('إخفاء الكلمات مع إمكانية الكشف التدريجي وزر التلميح'),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/quran/page/1');
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD32F2F).withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.format_list_bulleted_rounded, color: Color(0xFFD32F2F)),
                  ),
                  title: Row(
                    children: [
                      const Text('عرض سجل «أخطائي»', style: TextStyle(fontWeight: FontWeight.bold)),
                      if (_mistakesCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD32F2F),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            toArabicDigits(_mistakesCount),
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: const Text('مراجعة الكلمات والآيات التي تعثرت بها أثناء التسميع'),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MistakesLogScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
