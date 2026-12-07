import 'dart:async';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'app/theme/app_theme.dart';
import 'app/theme/font_scale.dart';
import 'core/services/notification_service.dart';
import 'core/storage/hive_boxes.dart';
import 'features/onboarding/data/onboarding_service.dart';
import 'features/prayer_times/data/prayer_alarm_scheduler.dart';
import 'features/quran/data/tafsir_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize local cache first (essential for app state)
  try {
    await HiveBoxes.init();
  } catch (e) {
    debugPrint('Hive initialization error: $e');
  }

  // 2. Load theme preference (defaults to Warm Quran Parchment Light Mode if unset)
  //    and the global font-size preference (defaults to medium, factor 1.0).
  ThemeMode initialThemeMode = ThemeMode.light;
  AppFontSize initialFontSize = AppFontSize.medium;
  try {
    final prefs = await SharedPreferences.getInstance();
    final modeStr = prefs.getString(ThemeNotifier.prefKey);
    if (modeStr == 'dark') {
      initialThemeMode = ThemeMode.dark;
    } else if (modeStr == 'light') {
      initialThemeMode = ThemeMode.light;
    } else {
      initialThemeMode = ThemeMode.light;
    }
    initialFontSize = AppFontSize.fromName(prefs.getString(FontScaleNotifier.prefKey));
  } catch (e) {
    debugPrint('Theme/font-size preference load error: $e');
  }

  // 3. Onboarding flag: show the welcome screen only on first launch.
  try {
    onboardingCompleted = await OnboardingService.isCompleted();
  } catch (e) {
    debugPrint('Onboarding flag load error: $e');
  }

  // 4. Initialize JustAudioBackground BEFORE any AudioPlayer instance is accessed
  if (!kIsWeb) {
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.example.miqat.channel.audio',
        androidNotificationChannelName: 'تشغيل الصوتيات الإسلامية',
        androidNotificationOngoing: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      );
    } catch (e) {
      debugPrint('JustAudioBackground init error: $e');
    }
  }

  // 5. Launch UI immediately!
  runApp(
    ProviderScope(
      overrides: [
        themeModeProvider.overrideWith(
          (ref) => ThemeNotifier(initialMode: initialThemeMode),
        ),
        fontScaleProvider.overrideWith(
          (ref) => FontScaleNotifier(initialSize: initialFontSize),
        ),
      ],
      child: const MiqatApp(),
    ),
  );

  // 6. Initialize background services asynchronously without blocking startup
  unawaited(_initBackgroundServices());
}

Future<void> _initBackgroundServices() async {
  // Preload Tafsir Al-Muyassar in background for instant O(1) retrieval
  unawaited(TafsirService.loadTafsir());

  if (kIsWeb) return;

  // Notifications and Prayer Alarms
  try {
    final notifications = NotificationService.instance;
    await notifications.init(onTap: _openFromNotification);

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await AndroidAlarmManager.initialize();
      } catch (e) {
        debugPrint('AndroidAlarmManager init error: $e');
      }

      try {
        await notifications.requestPermission();
      } catch (e) {
        debugPrint('Notification permission error: $e');
      }

      try {
        final scheduler = PrayerAlarmScheduler();
        await scheduler.rescheduleAll();
        await scheduler.ensurePeriodicRefresh();
      } catch (e) {
        debugPrint('Prayer alarm scheduling error: $e');
      }
    }

    // App was launched by tapping a notification (cold start)
    final launchPayload = await notifications.initialPayload();
    if (launchPayload != null && launchPayload.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => appRouter.go(launchPayload));
    }
  } catch (e) {
    debugPrint('Background services init error: $e');
  }
}

void _openFromNotification(String? payload) {
  if (payload != null && payload.isNotEmpty) {
    appRouter.go(payload);
  }
}
