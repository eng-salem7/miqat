import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme/app_theme.dart';
import 'theme/font_scale.dart';

class MiqatApp extends ConsumerWidget {
  const MiqatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final fontSize = ref.watch(fontScaleProvider);

    return MaterialApp.router(
      title: 'ميقات',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // حجم الخط العام (البند 9): عامل المستخدم يُضرب في عامل
      // إمكانية الوصول في الجهاز فيبقى إعداد النظام محترماً ويُضاف
      // فوقه خيار التطبيق، ويُطبَّق على كل نصوص التطبيق — الآيات
      // بخط المصحف والأرقام المشرقية والقصص والأذكار — دون تغيير
      // نوع الخط نفسه.
      builder: (context, child) {
        final systemScaler = MediaQuery.textScalerOf(context);
        final combined = TextScaler.linear(
          systemScaler.scale(1) * fontSize.factor,
        );
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: combined),
          child: child!,
        );
      },
      routerConfig: appRouter,
    );
  }
}
