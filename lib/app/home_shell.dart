import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/adhkar/presentation/screens/adhkar_list_screen.dart';
import '../features/islamic_library/presentation/screens/islamic_library_screen.dart';
import '../features/prayer_times/presentation/screens/prayer_times_screen.dart';
import '../features/quran/presentation/screens/quran_home_screen.dart';
import '../features/tasbeeh/presentation/screens/tasbeeh_screen.dart';
import 'theme/app_theme.dart';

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
                      ? [const Color(0xFF0A1622), const Color(0xFF1B7A8C)]
                      : [const Color(0xFF156575), const Color(0xFF2A8396)],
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
              leading: const Icon(Icons.format_list_bulleted_rounded, color: Color(0xFFD32F2F)),
              title: const Text('سجل أخطائي'),
              subtitle: const Text('مراجعة الكلمات المتعثرة في التسميع'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/mistakes');
              },
            ),
            ListTile(
              leading: const Icon(Icons.quiz_rounded, color: Color(0xFF1565C0)),
              title: const Text('اختبر حفظك'),
              subtitle: const Text('توليد مسابقات قرآنية أوفلاين'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/quiz');
              },
            ),
            ListTile(
              leading: const Icon(Icons.mic_rounded, color: Color(0xFF2E7D32)),
              title: const Text('التسميع بالصوت'),
              subtitle: const Text('سمّع سورة أو جزءاً، والآيات تظهر كلمة كلمة'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/tasmee');
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month_rounded, color: Color(0xFF6A1B9A)),
              title: const Text('الاختبار اليومي'),
              subtitle: const Text('مراجعة الأخطاء المستحقة بالتكرار المتباعد'),
              onTap: () {
                Navigator.pop(context);
                context.push('/hifz/daily-review');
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
          PrayerTimesScreen(),
          QuranHomeScreen(),
          IslamicLibraryScreen(),
          AdhkarListScreen(),
          TasbeehScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.access_time_outlined),
            selectedIcon: Icon(Icons.access_time_filled),
            label: 'الصلاة',
          ),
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
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded),
            label: 'التسبيح',
          ),
        ],
      ),
    );
  }
}
