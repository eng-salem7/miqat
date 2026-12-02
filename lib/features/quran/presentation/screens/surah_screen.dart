import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/quran_providers.dart';
import 'quran_page_screen.dart';

/// Opens a surah at its first page. Kept as a route so /quran/surah/:number still works.
class SurahScreen extends ConsumerWidget {
  const SurahScreen({super.key, required this.surahNumber});

  final int surahNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(quranDataProvider);

    return dataAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(body: Center(child: Text('تعذّر تحميل السورة\n$error'))),
      data: (data) {
        final firstPage = data.surah(surahNumber).ayahs.first.page;
        return QuranPageScreen(initialPage: firstPage);
      },
    );
  }
}
