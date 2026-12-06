import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/names_of_allah_service.dart';
import '../../domain/names_of_allah_model.dart';

class NamesOfAllahScreen extends StatefulWidget {
  const NamesOfAllahScreen({super.key});

  @override
  State<NamesOfAllahScreen> createState() => _NamesOfAllahScreenState();
}

class _NamesOfAllahScreenState extends State<NamesOfAllahScreen> {
  bool _isLoading = true;
  List<NameOfAllah> _names = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  Future<void> _loadNames() async {
    setState(() => _isLoading = true);
    try {
      final names = await NamesOfAllahService.instance.getNames();
      if (mounted) {
        setState(() {
          _names = names;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل أسماء الله الحسنى: $e')),
        );
      }
    }
  }

  void _showNameDetails(NameOfAllah name) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFFBF9F4),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B3D2E),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    name.name,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFC5A059),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  '${name.transliteration} • ${name.meaningEn}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF8C6D37),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Divider(color: Color(0xFFE5D4A3), height: 24),
              const Text(
                'المعنى والدلالة:',
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0B3D2E),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                name.meaningAr,
                style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 16,
                  height: 1.9,
                  color: Color(0xFF1B2E24),
                ),
              ),
              if (name.virtue != null && name.virtue!.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFC5A059).withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFC5A059).withAlpha(80)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الأثر الإيماني والفضل:',
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF8C6D37),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        name.virtue!,
                        style: const TextStyle(fontSize: 13, height: 1.6, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _names.where((n) {
      if (_searchQuery.isEmpty) return true;
      return n.name.contains(_searchQuery) ||
          n.meaningAr.contains(_searchQuery) ||
          n.transliteration.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'أسماء الله الحسنى ومعانيها',
          style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'ابحث عن اسم من أسماء الله الحسنى...',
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
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                        onTap: () => _showNameDetails(item),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AndalusianPalette.card(isDark),
                            borderRadius: BorderRadius.circular(14),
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
            ),
    );
  }
}
