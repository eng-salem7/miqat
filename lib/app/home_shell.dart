import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/adhkar/presentation/screens/adhkar_list_screen.dart';
import '../features/hifz/presentation/screens/hifz_hub_screen.dart';
import '../features/islamic_library/presentation/screens/islamic_library_screen.dart';
import '../features/prayer_times/presentation/screens/prayer_times_screen.dart';
import '../features/quran/presentation/screens/quran_home_screen.dart';
import 'theme/app_theme.dart';
import 'theme/font_scale.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final fontSize = ref.watch(fontScaleProvider);
    final isDark = themeMode == ThemeMode.dark;
    final goldCol = isDark ? AndalusianPalette.darkAccentGold : AndalusianPalette.lightAccentGold;
    final primaryCol = isDark ? AndalusianPalette.darkPrimary : AndalusianPalette.lightPrimary;

    return Scaffold(
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [AndalusianPalette.darkPrimary, AndalusianPalette.darkAccentGold]
                      : [AndalusianPalette.lightPrimary, AndalusianPalette.lightAccentGold],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: goldCol, width: 1.5),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/miqat.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.access_time_filled,
                              color: goldCol,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'تطبيق ميقات',
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'رفيقك اليومي للقرآن والصلاة',
                            style: TextStyle(fontSize: 12, color: goldCol),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(Icons.psychology_rounded, color: primaryCol),
              title: const Text('الحفظ والمراجعة', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('خريطة الحفظ، وضع التسميع، سجل أخطائي، والاختبارات'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz');
              },
            ),
            ListTile(
              leading: Icon(Icons.map_rounded, color: goldCol),
              title: const Text('خريطة المحفوظ'),
              subtitle: const Text('متابعة إتقان الـ ١١٤ سورة'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/map');
              },
            ),
            ListTile(
              leading: Icon(Icons.format_list_bulleted_rounded, color: goldCol),
              title: const Text('سجل أخطائي'),
              subtitle: const Text('مراجعة الكلمات المتعثرة في التسميع'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/mistakes');
              },
            ),
            ListTile(
              leading: Icon(Icons.quiz_rounded, color: goldCol),
              title: const Text('اختبر حفظك'),
              subtitle: const Text('توليد مسابقات قرآنية أوفلاين'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/quiz');
              },
            ),
            ListTile(
              leading: Icon(Icons.mic_rounded, color: goldCol),
              title: const Text('التسميع بالصوت'),
              subtitle: const Text('سمّع سورة أو جزءاً، والآيات تظهر كلمة كلمة'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/tasmee');
              },
            ),
            ListTile(
              leading: Icon(Icons.calendar_month_rounded, color: goldCol),
              title: const Text('الاختبار اليومي'),
              subtitle: const Text('مراجعة الأخطاء المستحقة بالتكرار المتباعد'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/daily-review');
              },
            ),
            ListTile(
              leading: Icon(Icons.self_improvement_rounded, color: goldCol),
              title: const Text('تعلّم الصلاة', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('أركان الصلاة وخطواتها بحركة متحركة تفاعلية'),
              onTap: () {
                Navigator.pop(context);
                context.push('/prayer-learning');
              },
            ),
            const Divider(),
            ListTile(
              leading: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                color: goldCol,
              ),
              title: Text(
                isDark ? 'التبديل إلى الوضع النهاري' : 'التبديل إلى الوضع الليلي',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                isDark ? 'نمط قرطبة المشرق' : 'نمط الأندلس الليلي الفيروزي',
              ),
              onTap: () {
                ref.read(themeModeProvider.notifier).toggleTheme();
                Navigator.pop(context);
              },
            ),
            const Divider(),
            // حجم الخط العام (البند 9): يُطبَّق فوراً على كل التطبيق
            // (القرآن والقصص والأذكار وكل الشاشات) ويُحفظ في
            // SharedPreferences عبر fontScaleProvider.
            ListTile(
              leading: Icon(Icons.format_size_rounded, color: goldCol),
              title: const Text('حجم الخط', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('يطبّق على القرآن والقصص والأذكار وكل الشاشات'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppFontSize.values.map((size) {
                  final selected = fontSize == size;
                  return ChoiceChip(
                    label: Text(
                      size.label,
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                        color: selected ? primaryCol : null,
                      ),
                    ),
                    selected: selected,
                    selectedColor: primaryCol.withValues(alpha: 0.18),
                    side: BorderSide(
                      color: selected ? primaryCol : AndalusianPalette.border(isDark),
                    ),
                    onSelected: (_) =>
                        ref.read(fontScaleProvider.notifier).setSize(size),
                  );
                }).toList(),
              ),
            ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.info_outline_rounded, color: primaryCol),
              title: const Text('عن المطور', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('المهندس سالم الوهاشي · تواصل مباشر'),
              onTap: () {
                Navigator.pop(context);
                context.push('/about-developer');
              },
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          QuranHomeScreen(),
          IslamicLibraryScreen(),
          AdhkarListScreen(),
          HifzHubScreen(),
          PrayerTimesScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: 'القرآن',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories_rounded),
            label: 'المكتبة',
          ),
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            selectedIcon: Icon(Icons.wb_sunny_rounded),
            label: 'الأذكار',
          ),
          NavigationDestination(
            icon: Icon(Icons.psychology_outlined),
            selectedIcon: Icon(Icons.psychology_rounded),
            label: 'الحفظ',
          ),
          NavigationDestination(
            icon: Icon(Icons.access_time_outlined),
            selectedIcon: Icon(Icons.access_time_filled),
            label: 'الصلاة',
          ),
        ],
      ),
    );
  }
}
