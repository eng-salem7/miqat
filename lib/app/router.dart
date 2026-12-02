import 'package:go_router/go_router.dart';

import '../features/adhkar/presentation/screens/adhkar_list_screen.dart';
import '../features/islamic_library/presentation/screens/islamic_library_screen.dart';
import '../features/quran/presentation/screens/quran_page_screen.dart';
import '../features/quran/presentation/screens/surah_screen.dart';
import '../features/hifz/presentation/screens/hifz_hub_screen.dart';
import '../features/hifz/presentation/screens/memorization_map_screen.dart';
import '../features/hifz/presentation/screens/mistakes_log_screen.dart';
import '../features/hifz/presentation/screens/hifz_quiz_setup_screen.dart';
import '../features/hifz/presentation/screens/tasmee_screen.dart';
import '../features/hifz/presentation/screens/daily_review_screen.dart';
import '../features/about/presentation/screens/about_developer_screen.dart';
import 'home_shell.dart';

/// Nested routes so that "back" works after a notification opens a page.
final GoRouter appRouter = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeShell(),
      routes: [
        GoRoute(
          path: 'adhkar',
          builder: (context, state) => const AdhkarListScreen(),
        ),
        GoRoute(
          path: 'library',
          builder: (context, state) => const IslamicLibraryScreen(),
        ),
        GoRoute(
          path: 'hifz',
          builder: (context, state) => const HifzHubScreen(),
          routes: [
            GoRoute(
              path: 'map',
              builder: (context, state) => const MemorizationMapScreen(),
            ),
            GoRoute(
              path: 'mistakes',
              builder: (context, state) => const MistakesLogScreen(),
            ),
            GoRoute(
              path: 'quiz',
              builder: (context, state) => const HifzQuizSetupScreen(),
            ),
            GoRoute(
              path: 'tasmee',
              builder: (context, state) {
                final query = state.uri.queryParameters;
                return TasmeeScreen(
                  surahNumber:
                      int.tryParse(query['surah'] ?? '') ?? 1,
                  fromAyah: int.tryParse(query['fromAyah'] ?? ''),
                  toAyah: int.tryParse(query['toAyah'] ?? ''),
                  juzNumber: int.tryParse(query['juz'] ?? ''),
                );
              },
            ),
            GoRoute(
              path: 'daily-review',
              builder: (context, state) => const DailyReviewScreen(),
            ),
          ],
        ),
        GoRoute(
          path: 'about-developer',
          builder: (context, state) => const AboutDeveloperScreen(),
        ),
        GoRoute(
          path: 'quran/page/:page',
          builder: (context, state) => QuranPageScreen(
            initialPage: int.parse(state.pathParameters['page']!),
          ),
        ),
        GoRoute(
          path: 'quran/surah/:number',
          builder: (context, state) => SurahScreen(
            surahNumber: int.parse(state.pathParameters['number']!),
          ),
        ),
      ],
    ),
  ],
);
