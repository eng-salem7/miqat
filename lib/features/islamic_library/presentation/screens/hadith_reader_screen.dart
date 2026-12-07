import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/widgets/miqat_widgets.dart';
import 'package:miqat/features/quran/domain/quran_text.dart';
import '../../data/hadith_service.dart';
import '../../domain/hadith_models.dart';

class HadithReaderScreen extends StatefulWidget {
  const HadithReaderScreen({super.key, required this.collectionInfo});

  final HadithCollectionInfo collectionInfo;

  @override
  State<HadithReaderScreen> createState() => _HadithReaderScreenState();
}

class _HadithReaderScreenState extends State<HadithReaderScreen> {
  bool _isLoading = true;
  HadithCollection? _collection;
  String _searchQuery = '';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
  int? _selectedChapterId;
  double _fontSize = 18.0;

  @override
  void initState() {
    super.initState();
    _loadCollection();
  }

  Future<void> _loadCollection() async {
    setState(() => _isLoading = true);
    try {
      final collection = await HadithService.instance.loadCollection(widget.collectionInfo);
      if (mounted) {
        setState(() {
          _collection = collection;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل أحاديث ${widget.collectionInfo.title}: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.collectionInfo.title,
          style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.text_decrease),
            onPressed: _fontSize > 14 ? () => setState(() => _fontSize -= 2) : null,
          ),
          IconButton(
            icon: const Icon(Icons.text_increase),
            onPressed: _fontSize < 28 ? () => setState(() => _fontSize += 2) : null,
          ),
          const ThemeToggleButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _collection == null
              ? const EmptyState(
                  icon: Icons.menu_book_outlined,
                  title: 'لا توجد أحاديث متاحة',
                  message: 'تعذّر تحميل هذه المجموعة، جرّب فتحها لاحقاً.',
                )
              : Column(
                  children: [
                    _buildHeader(),
                    _buildSearchBar(),
                    if (_collection!.chapters.isNotEmpty) _buildChapterFilter(),
                    Expanded(
                      child: _buildHadithList(),
                    ),
                  ],
                ),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: const Color(0xFF0B3D2E),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.menu_book, color: Color(0xFFC5A059), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.collectionInfo.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Amiri',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  '${widget.collectionInfo.author} • ${toArabicDigits(_collection!.hadiths.length)} حديثاً',
                  style: const TextStyle(color: Color(0xFFE0E0E0), fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'ابحث في نصوص الأحاديث الشريفة...',
          prefixIcon: Icon(Icons.search, color: AndalusianPalette.heading(isDark)),
          filled: true,
          fillColor: AndalusianPalette.card(isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: const Color(0xFFC5A059).withAlpha(100)),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
        ),
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
      ),
    );
  }

  Widget _buildChapterFilter() {
    final chapters = _collection!.chapters;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: chapters.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            final isSelected = _selectedChapterId == null;
            return ChoiceChip(
              selected: isSelected,
              label: const Text('جميع الأبواب'),
              selectedColor: const Color(0xFF0B3D2E),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF0B3D2E),
                fontSize: 12,
              ),
              onSelected: (_) => setState(() => _selectedChapterId = null),
            );
          }

          final chapter = chapters[index - 1];
          final isSelected = _selectedChapterId == chapter.id;
          return ChoiceChip(
            selected: isSelected,
            label: Text(chapter.arabic),
            selectedColor: const Color(0xFF0B3D2E),
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: isSelected ? Colors.white : const Color(0xFF0B3D2E),
              fontSize: 12,
            ),
            onSelected: (_) => setState(() => _selectedChapterId = chapter.id),
          );
        },
      ),
    );
  }

  Widget _buildHadithList() {
    final filtered = _collection!.hadiths.where((h) {
      if (_selectedChapterId != null && h.chapterId != _selectedChapterId) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        return h.arabic.contains(_searchQuery) ||
            (h.englishText?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: _searchQuery.isNotEmpty
            ? 'لا توجد نتائج مطابقة لبحثك'
            : 'لا توجد أحاديث في هذا الباب',
        message: _searchQuery.isNotEmpty
            ? 'جرّب كلمة أخرى من نص الحديث.'
            : 'اختر باباً آخر من فصول الكتاب.',
        actionLabel: _searchQuery.isNotEmpty ? 'مسح البحث' : null,
        onAction: _searchQuery.isNotEmpty
            ? () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              }
            : null,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final hadith = filtered[index];
        return _buildHadithCard(hadith);
      },
    );
  }

  Widget _buildHadithCard(HadithItem hadith) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Lookup chapter name if available
    final chapter = _collection!.chapters.firstWhere(
      (c) => c.id == hadith.chapterId,
      orElse: () => const HadithChapter(id: 0, bookId: 0, arabic: ''),
    );

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: const Color(0xFFC5A059).withAlpha(80)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hadith Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B3D2E),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'الحديث ${toArabicDigits(hadith.idInBook > 0 ? hadith.idInBook : hadith.id)}',
                    style: const TextStyle(
                      color: Color(0xFFC5A059),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (chapter.arabic.isNotEmpty)
                  Expanded(
                    child: Text(
                      chapter.arabic,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37),
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                IconButton(
                  tooltip: 'نسخ الحديث الشريف',
                  icon: Icon(Icons.copy_rounded, size: 18, color: isDark ? AndalusianPalette.darkAccentGold : const Color(0xFF8C6D37)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: hadith.arabic));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ الحديث الشريف بنجاح')),
                    );
                  },
                ),
              ],
            ),
            const Divider(color: Color(0xFFE5D4A3), height: 16),

            // Arabic Matn (نص الحديث الشريف)
            Text(
              hadith.arabic,
              textAlign: TextAlign.justify,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: _fontSize,
                height: 2.1,
                color: AndalusianPalette.textPrimary(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
