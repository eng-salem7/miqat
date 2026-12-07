import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import '../../../../core/services/resume_store.dart';
import '../../data/comprehensive_adhkar_data.dart';
import '../../domain/adhkar_models.dart';
import '../../../tasbeeh/presentation/screens/tasbeeh_screen.dart';
import 'adhkar_reading_screen.dart';

/// Shows categories of Adhkar with quick navigation to specific reading sessions.
class AdhkarListScreen extends ConsumerStatefulWidget {
  const AdhkarListScreen({super.key});

  @override
  ConsumerState<AdhkarListScreen> createState() => _AdhkarListScreenState();
}

class _AdhkarListScreenState extends ConsumerState<AdhkarListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredCategories = _query.isEmpty
        ? adhkarCategories
        : adhkarCategories.where((c) {
            return c.title.contains(_query) || c.description.contains(_query);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'حصن المسلم والأذكار',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            // بطاقة التسبيح: المسبحة الإلكترونية داخل الأذكار بعد نقلها
            // من الشريط السفلي (حلّ محلها تبويب الحفظ).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.primary.withAlpha(80),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TasbeehScreen(),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withAlpha(18),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withAlpha(30),
                            ),
                          ),
                          child: Icon(
                            Icons.touch_app_rounded,
                            color: Theme.of(context).colorScheme.primary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'التسبيح',
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'المسبحة الإلكترونية — سبّح وعدّادك محفوظ',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withAlpha(170),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_ios,
                          size: 13,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'ابحث في أقسام الأذكار...',
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF0B3D2E)),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFC5A059)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: const Color(0xFFC5A059).withAlpha(100)),
                  ),
                ),
                onChanged: (val) => setState(() => _query = val.trim()),
              ),
            ),

            // Categories List
            Expanded(
              child: filteredCategories.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'لا توجد أقسام مطابقة',
                      message: 'جرّب كلمة بحث أخرى من أسماء أقسام الأذكار.',
                      actionLabel: 'مسح البحث',
                      onAction: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: filteredCategories.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final cat = filteredCategories[index];
                  final count = allDetailedAdhkar.where((d) => d.categoryId == cat.id).length;

                  return _CategoryCard(
                    category: cat,
                    itemCount: count,
                    onTap: () {
                      ref.read(resumeProvider.notifier).saveDhikr(
                            categoryId: cat.id,
                            title: cat.title,
                          );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdhkarReadingScreen(category: cat),
                        ),
                      );
                    },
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

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.itemCount,
    required this.onTap,
  });

  final AdhkarCategoryItem category;
  final int itemCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(80)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Category Icon Container
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D2E).withAlpha(18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0B3D2E).withAlpha(30)),
                ),
                child: Icon(
                  category.icon,
                  color: const Color(0xFF0B3D2E),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),

              // Title and Description
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          category.title,
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B3D2E),
                          ),
                        ),
                        if (category.badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFC5A059).withAlpha(30),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              category.badge!,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF8C6D37),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      category.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Count & Arrow
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$itemCount أذكار',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF8C6D37),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 13,
                    color: Color(0xFF0B3D2E),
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
