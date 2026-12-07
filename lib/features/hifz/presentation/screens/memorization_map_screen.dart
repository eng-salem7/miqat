import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:miqat/app/theme/app_theme.dart';
import 'package:miqat/app/widgets/miqat_widgets.dart';
import 'package:miqat/features/quran/domain/quran_models.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import 'package:miqat/features/quran/presentation/providers/quran_providers.dart';
import 'package:miqat/features/hifz/data/memorization_store.dart';
import 'package:miqat/features/hifz/domain/memorization_models.dart';

/// Module 1: خريطة المحفوظ (Memorization Progress Map)
/// Color-coded grid of all 114 Surahs with status management, filters, and statistics.
class MemorizationMapScreen extends ConsumerStatefulWidget {
  const MemorizationMapScreen({super.key});

  @override
  ConsumerState<MemorizationMapScreen> createState() => _MemorizationMapScreenState();
}

class _MemorizationMapScreenState extends ConsumerState<MemorizationMapScreen> {
  final MemorizationStore _store = MemorizationStore.instance;

  Map<int, MemorizationStatus> _statuses = {};
  bool _isLoading = true;

  // Filters
  MemorizationStatus? _statusFilter; // null means all
  int? _juzFilter; // null means all

  @override
  void initState() {
    super.initState();
    _loadStatuses();
    _store.changeNotifier.addListener(_loadStatuses);
  }

  @override
  void dispose() {
    _store.changeNotifier.removeListener(_loadStatuses);
    super.dispose();
  }

  Future<void> _loadStatuses() async {
    final map = await _store.getAllStatuses();
    if (mounted) {
      setState(() {
        _statuses = map;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final quranDataAsync = ref.watch(quranDataProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text('خريطة المحفوظ (١١٤ سورة)'),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: const [ThemeToggleButton()],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E)))
          : quranDataAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(color: Color(0xFF0B3D2E))),
              error: (err, _) => Center(child: Text('خطأ في تحميل القرآن:\n$err')),
              data: (data) => _buildContent(data),
            ),
    );
  }

  Widget _buildContent(QuranData data) {
    final stats = _store.calculateStats(_statuses);
    final int mastered = stats['mastered'] as int? ?? 0;
    final int reviewing = stats['reviewing'] as int? ?? 0;
    final int unmemorized = stats['unmemorized'] as int? ?? 114;
    final double percent = stats['percent'] as double? ?? 0.0;

    // Filter surahs
    final filteredSurahs = data.surahs.where((s) {
      final st = _statuses[s.number] ?? MemorizationStatus.unmemorized;
      if (_statusFilter != null && st != _statusFilter) return false;
      if (_juzFilter != null) {
        final firstAyah = s.ayahs.first;
        if (firstAyah.juz != _juzFilter) return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        // Summary Card at top
        Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5D4A3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(8),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'متقن: ${toArabicDigits(mastered)} · مراجعة: ${toArabicDigits(reviewing)} · باقٍ: ${toArabicDigits(unmemorized)}',
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0B3D2E),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B3D2E).withAlpha(15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${toArabicDigits(percent.toInt())}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: percent / 100.0,
                  minHeight: 7,
                  backgroundColor: Colors.grey[200],
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0B3D2E)),
                ),
              ),
            ],
          ),
        ),

        // Filter Bar
        _buildFilterBar(),

        const Divider(height: 1, color: Color(0xFFE5D4A3)),

        // 114 Surahs Grid
        Expanded(
          child: filteredSurahs.isEmpty
              ? EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'لا توجد سور مطابقة',
                  message: 'غيّر الفلاتر المحددة (الحالة أو الجزء) لعرض السور.',
                  actionLabel: 'عرض كل السور',
                  onAction: () => setState(() {
                    _statusFilter = null;
                    _juzFilter = null;
                  }),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 1.15,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: filteredSurahs.length,
                  itemBuilder: (context, index) {
                    final surah = filteredSurahs[index];
                    final status = _statuses[surah.number] ?? MemorizationStatus.unmemorized;
                    return _buildSurahCard(surah, status);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // All
          _buildFilterChip('الكل', _statusFilter == null, () {
            setState(() => _statusFilter = null);
          }),
          const SizedBox(width: 6),
          // Mastered
          _buildFilterChip('متقن', _statusFilter == MemorizationStatus.mastered, () {
            setState(() => _statusFilter = MemorizationStatus.mastered);
          }, activeColor: const Color(0xFF0B3D2E)),
          const SizedBox(width: 6),
          // Reviewing
          _buildFilterChip('قيد المراجعة', _statusFilter == MemorizationStatus.reviewing, () {
            setState(() => _statusFilter = MemorizationStatus.reviewing);
          }, activeColor: const Color(0xFFC5A059)),
          const SizedBox(width: 6),
          // Unmemorized
          _buildFilterChip('غير محفوظ', _statusFilter == MemorizationStatus.unmemorized, () {
            setState(() => _statusFilter = MemorizationStatus.unmemorized);
          }, activeColor: const Color(0xFF757575)),
          const SizedBox(width: 12),
          // Juz Filter Dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5D4A3)),
            ),
            child: DropdownButton<int?>(
              value: _juzFilter,
              hint: const Text('الجزء (الكل)', style: TextStyle(fontSize: 12)),
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('كامل الأجزاء (٣٠)', style: TextStyle(fontSize: 12)),
                ),
                for (int j = 1; j <= 30; j++)
                  DropdownMenuItem<int?>(
                    value: j,
                    child: Text('الجزء ${toArabicDigits(j)}', style: const TextStyle(fontSize: 12)),
                  ),
              ],
              onChanged: (val) => setState(() => _juzFilter = val),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap, {Color? activeColor}) {
    final color = activeColor ?? const Color(0xFF0B3D2E);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? color : const Color(0xFFE5D4A3)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }

  Widget _buildSurahCard(Surah surah, MemorizationStatus status) {
    Color cardBorder;
    Color cardBg;
    Color titleColor;
    Color badgeColor;

    switch (status) {
      case MemorizationStatus.mastered:
        cardBorder = const Color(0xFF0B3D2E);
        cardBg = const Color(0xFFE8F5E9);
        titleColor = const Color(0xFF0B3D2E);
        badgeColor = const Color(0xFF2E7D32);
        break;
      case MemorizationStatus.reviewing:
        cardBorder = const Color(0xFFC5A059);
        cardBg = const Color(0xFFFFF8E1);
        titleColor = const Color(0xFF8C6D37);
        badgeColor = const Color(0xFFC5A059);
        break;
      case MemorizationStatus.unmemorized:
        cardBorder = const Color(0xFFE0E0E0);
        cardBg = Colors.white;
        titleColor = Colors.black87;
        badgeColor = const Color(0xFF9E9E9E);
        break;
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cardBorder, width: status == MemorizationStatus.unmemorized ? 1.0 : 1.6),
      ),
      color: cardBg,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showStatusSelector(surah, status),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Top Row: Surah Number and status icon
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(30),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      toArabicDigits(surah.number),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ),
                  Icon(status.icon, size: 16, color: badgeColor),
                ],
              ),
              // Surah Name
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  surah.name,
                  style: TextStyle(
                    fontFamily: 'Uthmani',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
              ),
              // Ayah count and status label
              Text(
                '${toArabicDigits(surah.ayahs.length)} آية · ${status.label}',
                style: TextStyle(
                  fontSize: 10,
                  color: badgeColor,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStatusSelector(Surah surah, MemorizationStatus currentStatus) {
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
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  'تحديث حالة حفظ ${surah.name}',
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B3D2E),
                  ),
                ),
                Text(
                  'سورة رقم (${toArabicDigits(surah.number)}) · ${toArabicDigits(surah.ayahs.length)} آية',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF8C6D37)),
                ),
                const SizedBox(height: 16),

                // Status Options
                for (final status in MemorizationStatus.values)
                  ListTile(
                    leading: Icon(status.icon, color: status.color),
                    title: Text(
                      status.label,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: status == currentStatus ? status.color : Colors.black87,
                      ),
                    ),
                    trailing: status == currentStatus
                        ? Icon(Icons.check_rounded, color: status.color)
                        : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      _store.setSurahStatus(surah.number, status);
                    },
                  ),

                const Divider(),

                // Open in reader button
                ListTile(
                  leading: const Icon(Icons.menu_book_rounded, color: Color(0xFF0B3D2E)),
                  title: const Text('قراءة السورة في المصحف'),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/quran/page/${surah.ayahs.first.page}');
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
