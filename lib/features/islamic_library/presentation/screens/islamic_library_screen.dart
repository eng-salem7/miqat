import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import '../../../../core/services/resume_store.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';

import '../../data/hadith_service.dart';
import '../../data/islamic_content_service.dart';
import '../../data/names_of_allah_service.dart';
import '../../data/prophet_stories_service.dart';
import '../../domain/hadith_models.dart';
import '../../domain/islamic_content.dart';
import '../../domain/names_of_allah_model.dart';
import '../../domain/prophet_story_models.dart';
import 'hadith_reader_screen.dart';
import 'names_of_allah_screen.dart';
import 'prophet_story_screen.dart';
import 'story_details_screen.dart';

/// The main organized Islamic Library Screen.
/// Contains:
/// 1. Stories of the Prophets (25 Prophets - in-depth & kids modes)
/// 2. Hadith Encyclopedia (The 40 Nawawi, Qudsi, Bukhari, Muslim, Malik)
/// 3. Islamic Stories (Qalb audio stories & classical Quranic stories)
/// 4. 99 Names of Allah & meanings
class IslamicLibraryScreen extends ConsumerStatefulWidget {
  const IslamicLibraryScreen({super.key});

  @override
  ConsumerState<IslamicLibraryScreen> createState() => _IslamicLibraryScreenState();
}

class _IslamicLibraryScreenState extends ConsumerState<IslamicLibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'المكتبة الإسلامية الشاملة',
          style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'بحث موحّد: القرآن والأذكار والمكتبة',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => context.push('/search'),
          ),
          const ThemeToggleButton(),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: false,
          labelColor: isDark
              ? AndalusianPalette.darkAccentGold
              : const Color(0xFF0B3D2E),
          unselectedLabelColor: AndalusianPalette.textSecondary(isDark),
          indicatorColor: isDark
              ? AndalusianPalette.darkAccentGold
              : const Color(0xFF0B3D2E),
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.auto_stories_rounded), text: 'قصص الأنبياء'),
            Tab(icon: Icon(Icons.menu_book_rounded), text: 'الأحاديث'),
            Tab(icon: Icon(Icons.import_contacts_rounded), text: 'قصص إسلامية'),
            Tab(icon: Icon(Icons.stars_rounded), text: 'أسماء الله'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Global Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'ابحث في محتوى المكتبة...',
                prefixIcon: Icon(Icons.search,
                    color: AndalusianPalette.heading(isDark)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AndalusianPalette.card(isDark),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFC5A059)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: const Color(0xFFC5A059).withAlpha(120)),
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
            ),
          ),

          // 4 Tab Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _ProphetStoriesTab(searchQuery: _searchQuery),
                _HadithCollectionsTab(searchQuery: _searchQuery),
                _ContentListView(
                  category: IslamicContentCategory.islamicStory,
                  searchQuery: _searchQuery,
                ),
                _NamesOfAllahTab(searchQuery: _searchQuery),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tab 1: Stories of the Prophets (25 Prophets)
class _ProphetStoriesTab extends StatelessWidget {
  const _ProphetStoriesTab({required this.searchQuery});

  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ProphetItem>>(
      future: ProphetStoriesService.instance.getProphetsList(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('تعذر تحميل قصص الأنبياء: ${snapshot.error}'));
        }

        final items = snapshot.data ?? [];
        final filtered = items.where((p) {
          if (searchQuery.isEmpty) return true;
          return p.nameAr.contains(searchQuery) ||
              p.summaryAr.contains(searchQuery) ||
              p.nameEn.toLowerCase().contains(searchQuery.toLowerCase());
        }).toList();

        if (filtered.isEmpty) {
          return EmptyState(
            icon: Icons.auto_stories_outlined,
            title: 'لا توجد قصص مطابقة',
            message: searchQuery.isEmpty
                ? 'لا توجد قصص متاحة حالياً.'
                : 'جرّب كلمة بحث أخرى من اسم النبي أو ملخص قصته.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final prophet = filtered[index];
            return _ProphetCard(prophet: prophet);
          },
        );
      },
    );
  }
}

class _ProphetCard extends ConsumerWidget {
  const _ProphetCard({required this.prophet});

  final ProphetItem prophet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(90)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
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
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF0B3D2E),
                    foregroundColor: const Color(0xFFC5A059),
                    radius: 18,
                    child: Text(
                      toArabicDigits(prophet.order),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          prophet.nameAr,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: AndalusianPalette.heading(isDark),
                          ),
                        ),
                        Text(
                          prophet.nameEn,
                          style: TextStyle(fontSize: 12, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37)),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_ios, size: 14, color: AndalusianPalette.heading(isDark)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                prophet.summaryAr,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, height: 1.6, color: AndalusianPalette.textPrimary(isDark)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AndalusianPalette.heading(isDark).withAlpha(15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('قراءة مفصلة + قصة ميسرة للأطفال',
                        style: TextStyle(
                            fontSize: 10,
                            color: AndalusianPalette.heading(isDark),
                            fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab 2: Hadith Encyclopedia (The 40 Collections & Major Sahih)
class _HadithCollectionsTab extends StatelessWidget {
  const _HadithCollectionsTab({required this.searchQuery});

  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    final collections = HadithService.availableCollections.where((c) {
      if (searchQuery.isEmpty) return true;
      return c.title.contains(searchQuery) ||
          c.author.contains(searchQuery) ||
          c.description.contains(searchQuery);
    }).toList();

    final forties = collections.where((c) => c.category == 'forties').toList();
    final sahihs = collections.where((c) => c.category == 'sahih').toList();

    if (collections.isEmpty) {
      return const EmptyState(
        icon: Icons.menu_book_outlined,
        title: 'لا توجد مجموعات مطابقة',
        message: 'جرّب كلمة بحث أخرى من اسم الكتاب أو مؤلفه.',
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        if (forties.isNotEmpty) ...[
          const _SectionHeader(
            title: 'كتب الأربعينات النبوية الجامعة',
            icon: Icons.auto_stories,
          ),
          const SizedBox(height: 8),
          ...forties.map((info) => _HadithCollectionCard(info: info)),
          const SizedBox(height: 16),
        ],
        if (sahihs.isNotEmpty) ...[
          const _SectionHeader(
            title: 'أمهات كتب السنة المعتمدة',
            icon: Icons.library_books,
          ),
          const SizedBox(height: 8),
          ...sahihs.map((info) => _HadithCollectionCard(info: info)),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(icon, size: 20, color: AndalusianPalette.heading(isDark)),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AndalusianPalette.heading(isDark),
          ),
        ),
      ],
    );
  }
}

class _HadithCollectionCard extends StatelessWidget {
  const _HadithCollectionCard({required this.info});

  final HadithCollectionInfo info;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(80)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0B3D2E),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.menu_book, color: Color(0xFFC5A059), size: 24),
        ),
        title: Text(
          info.title,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AndalusianPalette.heading(isDark),
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '${info.author} • ${toArabicDigits(info.count)} حديثاً',
              style: TextStyle(fontSize: 12, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37), fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              info.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: AndalusianPalette.textPrimary(isDark)),
            ),
          ],
        ),
        trailing: Icon(Icons.arrow_forward_ios, size: 14, color: AndalusianPalette.heading(isDark)),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => HadithReaderScreen(collectionInfo: info),
            ),
          );
        },
      ),
    );
  }
}

/// Tab 4: 99 Names of Allah
class _NamesOfAllahTab extends StatelessWidget {
  const _NamesOfAllahTab({required this.searchQuery});

  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<NameOfAllah>>(
      future: NamesOfAllahService.instance.getNames(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('تعذر تحميل أسماء الله الحسنى: ${snapshot.error}'));
        }

        final names = snapshot.data ?? [];
        final filtered = names.where((n) {
          if (searchQuery.isEmpty) return true;
          return n.name.contains(searchQuery) ||
              n.meaningAr.contains(searchQuery) ||
              n.transliteration.toLowerCase().contains(searchQuery.toLowerCase());
        }).toList();

        return Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0B3D2E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.stars, color: Color(0xFFC5A059), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '«إِنَّ لِلَّهِ تِسْعَةً وَتِسْعِينَ اسْمًا، مَنْ أَحْصَاهَا دَخَلَ الْجَنَّةَ»',
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'لا توجد أسماء مطابقة',
                      message: 'جرّب كلمة بحث أخرى من الاسم أو معناه.',
                    )
                  : GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 130,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.95,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final isDark = Theme.of(context).brightness == Brightness.dark;
                  final item = filtered[index];
                  return InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NamesOfAllahScreen(),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AndalusianPalette.card(isDark),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFC5A059).withAlpha(100),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(8),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            item.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AndalusianPalette.heading(isDark),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.transliteration,
                            style: TextStyle(fontSize: 10, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Tab 3: Islamic Stories (قصص إسلامية)
class _ContentListView extends ConsumerWidget {
  const _ContentListView({
    required this.category,
    required this.searchQuery,
  });

  final IslamicContentCategory category;
  final String searchQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = ref.watch(islamicContentListProvider(category));

    return asyncList.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
              const SizedBox(height: 12),
              Text('حدث خطأ أثناء تحميل المحتوى:\n$error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => ref.refresh(islamicContentListProvider(category)),
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
      data: (items) {
        final filtered = searchQuery.isEmpty
            ? items
            : items.where((i) {
                return i.title.contains(searchQuery) ||
                    i.contentBody.contains(searchQuery) ||
                    (i.author?.contains(searchQuery) ?? false);
              }).toList();

        if (filtered.isEmpty) {
          return EmptyState(
            icon: Icons.auto_stories_outlined,
            title: searchQuery.isEmpty ? 'لا يوجد محتوى متوفر حالياً' : 'لا توجد نتائج مطابقة',
            message: searchQuery.isEmpty
                ? 'ستظهر القصص الإسلامية هنا عند توفرها.'
                : 'جرّب كلمة بحث أخرى من عنوان القصة أو نصها.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final item = filtered[index];
            return _StoryCard(item: item);
          },
        );
      },
    );
  }
}

class _StoryCard extends ConsumerWidget {
  const _StoryCard({required this.item});

  final IslamicContent item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAudio = item.audioUrl != null && item.audioUrl!.isNotEmpty;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(80)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          ref.read(resumeProvider.notifier).saveStory(
                kind: 'islamic',
                id: item.id,
                title: item.title,
              );
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StoryDetailsScreen(story: item),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AndalusianPalette.heading(isDark).withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      hasAudio ? Icons.headphones_rounded : Icons.auto_stories,
                      color: AndalusianPalette.heading(isDark),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.title,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AndalusianPalette.heading(isDark),
                      ),
                    ),
                  ),
                  if (hasAudio)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC5A059).withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC5A059)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.volume_up_rounded, size: 12, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37)),
                          SizedBox(width: 3),
                          Text(
                            'صوتي',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.contentBody,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: AndalusianPalette.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (item.author != null)
                    Expanded(
                      child: Text(
                        item.author!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37),
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'قراءة القصة كاملة',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AndalusianPalette.heading(isDark),
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_ios, size: 12, color: AndalusianPalette.heading(isDark)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
