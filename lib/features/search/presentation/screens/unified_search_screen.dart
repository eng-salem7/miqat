import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import '../../../../core/services/resume_store.dart';
import '../../../adhkar/presentation/screens/adhkar_reading_screen.dart';
import '../../../islamic_library/presentation/screens/hadith_reader_screen.dart';
import '../../../islamic_library/presentation/screens/names_of_allah_screen.dart';
import '../../../islamic_library/presentation/screens/prophet_story_screen.dart';
import '../../../islamic_library/presentation/screens/story_details_screen.dart';
import '../../../quran/domain/quran_text.dart';
import '../../../quran/presentation/providers/quran_providers.dart';
import '../../data/unified_search_service.dart';

/// شاشة البحث الموحّد (البند 8): كلمة واحدة تبحث في القرآن والأذكار
/// والمكتبة معاً، والنتائج مقسّمة في شاشة واحدة: آيات (مع السورة ورقم
/// الآية والانتقال إلى صفحتها)، وأذكار (مع فئتها والانتقال إلى قراءتها)،
/// وعناصر من المكتبة (قصص أنبياء/أحاديث/أسماء الله/قصص إسلامية مع
/// الانتقال إليها). كل شيء من النصوص المحلية أوفلاين.
class UnifiedSearchScreen extends ConsumerStatefulWidget {
  const UnifiedSearchScreen({super.key});

  @override
  ConsumerState<UnifiedSearchScreen> createState() =>
      _UnifiedSearchScreenState();
}

class _UnifiedSearchScreenState extends ConsumerState<UnifiedSearchScreen> {
  final _controller = TextEditingController();
  String _query = '';
  Timer? _debounce;
  Future<UnifiedSearchResults>? _future;

  static const _suggestions = ['الصبر', 'الرحمة', 'الحمد', 'الصلاة', 'الجنة'];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _query = trimmed;
        _future = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final data = ref.read(quranDataProvider).valueOrNull;
      if (data == null || !mounted) return;
      setState(() {
        _query = trimmed;
        _future = UnifiedSearchService.searchAll(data, trimmed);
      });
    });
  }

  void _applySuggestion(String word) {
    _controller.text = word;
    _onQueryChanged(word);
    // إلغاء الانتظار: نفّذ البحث فوراً للاقتراح.
    _debounce?.cancel();
    final data = ref.read(quranDataProvider).valueOrNull;
    if (data != null) {
      setState(() {
        _query = word;
        _future = UnifiedSearchService.searchAll(data, word);
      });
    }
  }

  void _clearSearch() {
    _debounce?.cancel();
    _controller.clear();
    setState(() {
      _query = '';
      _future = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataAsync = ref.watch(quranDataProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('بحث موحّد'),
        actions: const [ThemeToggleButton()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'ابحث بكلمة واحدة في القرآن والأذكار والمكتبة...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AndalusianPalette.heading(isDark),
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: _clearSearch,
                      )
                    : null,
                filled: true,
                fillColor: AndalusianPalette.card(isDark),
                border: OutlineInputBorder(
                  borderRadius: AppDesign.innerBorderRadius,
                  borderSide: BorderSide(
                    color: AppDesign.gold(isDark),
                  ),
                ),
              ),
              onChanged: _onQueryChanged,
            ),
          ),
          Expanded(
            child: dataAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'تعذّر تحميل القرآن',
                message: 'لا يمكن البحث في الآيات الآن. أعد فتح الشاشة لاحقاً.\n$error',
              ),
              data: (_) => _buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_query.isEmpty) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final heading = AndalusianPalette.heading(isDark);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: heading.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_rounded,
                size: 48,
                color: AppDesign.gold(isDark),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'ابحث في كل شيء من مكان واحد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: heading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'اكتب كلمة واحدة — مثل «الصبر» أو «الرحمة» — لتجد الآيات والأذكار وقصص المكتبة المتعلقة بها، دون إنترنت.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.7,
                color: AndalusianPalette.textSecondary(isDark),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _suggestions
                  .map(
                    (word) => ActionChip(
                      label: Text(word),
                      onPressed: () => _applySuggestion(word),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      );
    }
    final future = _future;
    if (future == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return FutureBuilder<UnifiedSearchResults>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'تعذّر تنفيذ البحث',
            message: '${snapshot.error}',
            actionLabel: 'مسح البحث',
            onAction: _clearSearch,
          );
        }
        final results = snapshot.data ?? const UnifiedSearchResults();
        if (results.isEmpty) {
          return EmptyState(
            icon: Icons.search_off_rounded,
            title: 'لا توجد نتائج مطابقة',
            message: 'جرّب كلمة أخرى، أو كلمة أقصر وأعمّ مثل «الصبر».',
            actionLabel: 'مسح البحث',
            onAction: _clearSearch,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            if (results.ayahs.isNotEmpty)
              _buildSection(
                icon: Icons.menu_book_rounded,
                title: 'آيات قرآنية',
                count: results.ayahs.length,
                children: results.ayahs
                    .map(
                      (hit) => ListTile(
                        title: Text(
                          hit.ayah.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Uthmani',
                            fontSize: 18,
                          ),
                        ),
                        subtitle: Text(
                          '${hit.surah.name} · آية ${toArabicDigits(hit.ayah.numberInSurah)} · صفحة ${toArabicDigits(hit.ayah.page)}',
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () =>
                            context.push('/quran/page/${hit.ayah.page}'),
                      ),
                    )
                    .toList(),
              ),
            if (results.adhkar.isNotEmpty)
              _buildSection(
                icon: Icons.wb_sunny_rounded,
                title: 'الأذكار',
                count: results.adhkar.length,
                children: results.adhkar
                    .map(
                      (hit) => ListTile(
                        title: Text(
                          hit.dhikr.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${hit.category.title}${hit.dhikr.reference.isNotEmpty ? ' · ${hit.dhikr.reference}' : ''}',
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                AdhkarReadingScreen(category: hit.category),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            if (results.library.isNotEmpty)
              _buildSection(
                icon: Icons.auto_stories_rounded,
                title: 'المكتبة الإسلامية',
                count: results.library.length,
                children: results.library
                    .map(
                      (hit) => ListTile(
                        leading: Icon(_libraryIcon(hit.kind)),
                        title: Text(
                          hit.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          hit.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => _openLibraryHit(hit),
                      ),
                    )
                    .toList(),
              ),
          ],
        );
      },
    );
  }

  IconData _libraryIcon(LibraryHitKind kind) {
    switch (kind) {
      case LibraryHitKind.prophet:
        return Icons.person_rounded;
      case LibraryHitKind.hadith:
        return Icons.menu_book_rounded;
      case LibraryHitKind.name:
        return Icons.stars_rounded;
      case LibraryHitKind.story:
        return Icons.auto_stories_rounded;
    }
  }

  void _openLibraryHit(LibrarySearchHit hit) {
    switch (hit.kind) {
      case LibraryHitKind.prophet:
        final prophet = hit.prophet;
        if (prophet == null) return;
        ref.read(resumeProvider.notifier).saveStory(
              kind: 'prophet',
              id: prophet.id,
              title: prophet.nameAr,
            );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProphetStoryScreen(prophet: prophet),
          ),
        );
      case LibraryHitKind.story:
        final story = hit.story;
        if (story == null) return;
        ref.read(resumeProvider.notifier).saveStory(
              kind: 'islamic',
              id: story.id,
              title: story.title,
            );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoryDetailsScreen(story: story),
          ),
        );
      case LibraryHitKind.name:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const NamesOfAllahScreen(),
          ),
        );
      case LibraryHitKind.hadith:
        final info = hit.collectionInfo;
        if (info == null) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => HadithReaderScreen(collectionInfo: info),
          ),
        );
    }
  }

  Widget _buildSection({
    required IconData icon,
    required String title,
    required int count,
    required List<Widget> children,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.sectionSpacing),
      child: MiqatCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: Icon(icon, color: AppDesign.gold(isDark)),
              title: Text(
                '$title (${toArabicDigits(count)})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            ...children,
          ],
        ),
      ),
    );
  }
}
