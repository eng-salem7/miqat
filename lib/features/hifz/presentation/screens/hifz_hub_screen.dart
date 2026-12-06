import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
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

  Map<int, MemorizationStatus> _statuses = {};
  int _mistakesCount = 0;
  int _dueMistakesCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
    _memStore.changeNotifier.addListener(_loadData);
    _mistakesStore.countNotifier.addListener(_loadMistakesCount);
  }

  @override
  void dispose() {
    _memStore.changeNotifier.removeListener(_loadData);
    _mistakesStore.countNotifier.removeListener(_loadMistakesCount);
    super.dispose();
  }

  Future<void> _loadData() async {
    final map = await _memStore.getAllStatuses();
    final count = (await _mistakesStore.getMistakes()).length;
    final dueCount = (await _mistakesStore.dueMistakes()).length;
    if (mounted) {
      setState(() {
        _statuses = map;
        _mistakesCount = count;
        _dueMistakesCount = dueCount;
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
      backgroundColor: const Color(0xFFFDFBF7),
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
