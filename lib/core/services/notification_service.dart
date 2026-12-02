import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../constants/app_constants.dart';

/// Shows and schedules exact notifications for Adhan and post-prayer Adhkar.
/// Safe to call from background isolates and AlarmManager callbacks.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String adhanChannelId = 'miqat_adhan_channel_v3';
  static const String reminderChannelId = 'post_prayer_channel';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init({void Function(String? payload)? onTap}) async {
    if (kIsWeb || _ready) return;

    // Initialize Timezone database
    tz.initializeTimeZones();

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );

    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) => onTap?.call(response.payload),
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    // Channel 1: Exact Adhan Alarm with Custom Sound (miqat_adhan_channel_v3)
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        adhanChannelId,
        'تنبيهات الأذان - ميقات',
        description: 'تنبيهات الأذان بصوت كامل عند دخول وقت الصلاة',
        importance: Importance.max,
        sound: RawResourceAndroidNotificationSound('adhan'),
        playSound: true,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );

    // Channel 2: Silent Post-Prayer Reminder
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        reminderChannelId,
        'أذكار بعد الصلاة',
        description: 'تذكير صامت بأذكار دبر الصلاة',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    );

    _ready = true;
  }

  Future<void> requestPermission() async {
    if (kIsWeb) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Cold start notification launch payload.
  Future<String?> initialPayload() async {
    if (kIsWeb) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }

  /// Schedules an exact Adhan notification at [scheduledTime] with custom adhan.mp3 sound.
  Future<void> schedulePrayerAdhan({
    required int id,
    required String prayerName,
    required DateTime scheduledTime,
  }) async {
    if (kIsWeb) return;
    if (!scheduledTime.isAfter(DateTime.now())) return;

    final tzScheduledTime = tz.TZDateTime.from(scheduledTime, tz.local);

    const androidDetails = AndroidNotificationDetails(
      adhanChannelId,
      'تنبيهات الأذان - ميقات',
      channelDescription: 'تنبيهات الأذان بصوت كامل عند دخول وقت الصلاة',
      importance: Importance.max,
      priority: Priority.high,
      sound: RawResourceAndroidNotificationSound('adhan'),
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.public,
    );

    const iosDetails = DarwinNotificationDetails(
      sound: 'adhan.caf',
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    try {
      await _plugin.zonedSchedule(
        id,
        'حان الآن وقت صلاة $prayerName',
        'حيّ على الصلاة، حيّ على الفلاح',
        tzScheduledTime,
        const NotificationDetails(android: androidDetails, iOS: iosDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: AppConstants.prayerTimesRoute,
      );
    } catch (e) {
      debugPrint('Exact alarm scheduling failed, falling back to inexact: $e');
      try {
        await _plugin.zonedSchedule(
          id,
          'حان الآن وقت صلاة $prayerName',
          'حيّ على الصلاة، حيّ على الفلاح',
          tzScheduledTime,
          const NotificationDetails(android: androidDetails, iOS: iosDetails),
          androidScheduleMode: AndroidScheduleMode.inexact,
          payload: AppConstants.prayerTimesRoute,
        );
      } catch (_) {}
    }
  }

  /// Schedules a 5-second test notification so the user can verify the adhan sound on lock screen.
  Future<void> scheduleTestAdhan() async {
    if (kIsWeb) return;
    final scheduledTime = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));

    const androidDetails = AndroidNotificationDetails(
      adhanChannelId,
      'تنبيهات الأذان - ميقات',
      channelDescription: 'تنبيهات الأذان بصوت كامل عند دخول وقت الصلاة',
      importance: Importance.max,
      priority: Priority.high,
      sound: RawResourceAndroidNotificationSound('adhan'),
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.public,
    );

    const iosDetails = DarwinNotificationDetails(
      sound: 'adhan.caf',
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    try {
      await _plugin.zonedSchedule(
        9999,
        'تجربة صوت الأذان - ميقات',
        'الله أكبر، الله أكبر.. حيّ على الصلاة، حيّ على الفلاح',
        scheduledTime,
        const NotificationDetails(android: androidDetails, iOS: iosDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: AppConstants.prayerTimesRoute,
      );
    } catch (e) {
      debugPrint('Test alarm exact scheduling failed, falling back: $e');
      try {
        await _plugin.zonedSchedule(
          9999,
          'تجربة صوت الأذان - ميقات',
          'الله أكبر، الله أكبر.. حيّ على الصلاة، حيّ على الفلاح',
          scheduledTime,
          const NotificationDetails(android: androidDetails, iOS: iosDetails),
          androidScheduleMode: AndroidScheduleMode.inexact,
          payload: AppConstants.prayerTimesRoute,
        );
      } catch (_) {}
    }
  }

  /// Schedules a silent post-prayer remembrance reminder 15 minutes after Adhan.
  Future<void> schedulePostPrayerReminder({
    required int id,
    required String prayerName,
    required DateTime scheduledTime,
  }) async {
    if (kIsWeb) return;
    if (!scheduledTime.isAfter(DateTime.now())) return;

    final tzScheduledTime = tz.TZDateTime.from(scheduledTime, tz.local);

    const androidDetails = AndroidNotificationDetails(
      reminderChannelId,
      'أذكار بعد الصلاة',
      channelDescription: 'تذكير صامت بأذكار دبر الصلاة',
      importance: Importance.low,
      priority: Priority.low,
      playSound: false,
      enableVibration: false,
    );

    try {
      await _plugin.zonedSchedule(
        id,
        'تقبل الله، لا تنسَ أذكار دبر الصلاة',
        'بعد صلاة $prayerName',
        tzScheduledTime,
        const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: AppConstants.adhkarRoute,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id,
          'تقبل الله، لا تنسَ أذكار دبر الصلاة',
          'بعد صلاة $prayerName',
          tzScheduledTime,
          const NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexact,
          payload: AppConstants.adhkarRoute,
        );
      } catch (_) {}
    }
  }

  /// Immediate Adhan display (for background isolate trigger).
  Future<void> showAdhan({required int id, required String prayerName}) async {
    if (kIsWeb) return;
    const androidDetails = AndroidNotificationDetails(
      adhanChannelId,
      'تنبيهات الأذان - ميقات',
      channelDescription: 'تنبيهات الأذان بصوت كامل عند دخول وقت الصلاة',
      importance: Importance.max,
      priority: Priority.high,
      sound: RawResourceAndroidNotificationSound('adhan'),
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.public,
    );

    await _plugin.show(
      id,
      'حان الآن وقت صلاة $prayerName',
      'حيّ على الصلاة، حيّ على الفلاح',
      const NotificationDetails(android: androidDetails),
      payload: AppConstants.prayerTimesRoute,
    );
  }

  /// Immediate post-prayer reminder.
  Future<void> showPostPrayerReminder({required int id, required String prayerName}) async {
    if (kIsWeb) return;
    const androidDetails = AndroidNotificationDetails(
      reminderChannelId,
      'أذكار بعد الصلاة',
      channelDescription: 'تذكير صامت بأذكار دبر الصلاة',
      importance: Importance.low,
      priority: Priority.low,
      playSound: false,
      enableVibration: false,
    );

    await _plugin.show(
      id,
      'تقبل الله، لا تنسَ أذكار دبر الصلاة والاستغفار',
      'بعد صلاة $prayerName',
      const NotificationDetails(android: androidDetails),
      payload: AppConstants.adhkarRoute,
    );
  }

  Future<void> cancel(int id) async {
    if (kIsWeb) return;
    await _plugin.cancel(id);
  }

  Future<void> cancelAll() async {
    if (kIsWeb) return;
    await _plugin.cancelAll();
  }
}
