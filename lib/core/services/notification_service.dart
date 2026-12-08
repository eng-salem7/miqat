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

  // قناة الأذان v4: رُفعت نسختها لأن أندرويد لا يحدّث قناة أُنشئت من قبل.
  // القناة v3 أُنشئت على الأجهزة قبل وجود ملف adhan.mp3 أصلاً (أُضيف بعدها)،
  // فبقيت بلا صوت مهما تغيّر الكود؛ النسخة الجديدة تجبر النظام على إنشاء
  // قناة جديدة بالصوت الصحيح.
  static const String adhanChannelId = 'miqat_adhan_channel_v4';
  static const String reminderChannelId = 'post_prayer_channel';
  static const String reviewChannelId = 'hifz_review_channel';

  /// معرّف إشعار تذكير المراجعة اليومي.
  static const int dailyReviewReminderId = 9001;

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

    // Channel 1: Exact Adhan Alarm with Custom Sound (miqat_adhan_channel_v4)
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

    // Channel 3: Daily Hifz Review Reminder (default sound)
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        reviewChannelId,
        'تذكير مراجعة الحفظ',
        description: 'تذكير يومي بالآيات المستحقة للمراجعة قبل نسيانها',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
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

  /// هل يسمح النظام حالياً بجدولة منبهات دقيقة (أندرويد 12+، إذن
  /// SCHEDULE_EXACT_ALARM)؟ فحص صامت بلا أي واجهة. خارج أندرويد يُرجع true.
  Future<bool> isExactAlarmGranted() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// يطلب إذن المنبه الدقيق من النظام (أندرويد 12+). يفتح صفحة إعدادات
  /// النظام «المنبّهات والتذكيرات» إن لم يكن الإذن ممنوحاً، ويُرجع true
  /// فقط إن صار الإذن ممنوحاً. بلا الإذن تسقط جدولة exactAllowWhileIdle
  /// إلى inexact فيتأخر الأذان أو يصل بلا صوت.
  Future<bool> requestExactAlarmPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestExactAlarmsPermission() ?? false;
    } catch (_) {
      return false;
    }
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
  /// Returns true when the exact alarm was scheduled, false when it fell
  /// back to an inexact schedule (e.g. exact-alarm permission denied) or
  /// when the time is not in the future.
  Future<bool> schedulePrayerAdhan({
    required int id,
    required String prayerName,
    required DateTime scheduledTime,
  }) async {
    if (kIsWeb) return false;
    if (!scheduledTime.isAfter(DateTime.now())) return false;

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
      return true;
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
      return false;
    }
  }

  /// Schedules a 5-second test notification so the user can verify the adhan sound on lock screen.
  /// Returns true when the exact test alarm was scheduled, false when it
  /// fell back to inexact (exact-alarm permission denied).
  Future<bool> scheduleTestAdhan() async {
    if (kIsWeb) return false;
    // التهيئة هنا عمداً: زر التجربة قد يُضغط قبل اكتمال التهيئة الخلفية
    // في main، وبدونها تُجدول التجربة قبل إنشاء القناة بالصوت.
    await init();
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
      return true;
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
      return false;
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

    // كان هذا المسار بلا تفاصيل iOS إطلاقاً فيصدر الإشعار صامتاً على آيفون.
    const iosDetails = DarwinNotificationDetails(
      sound: 'adhan.caf',
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    await _plugin.show(
      id,
      'حان الآن وقت صلاة $prayerName',
      'حيّ على الصلاة، حيّ على الفلاح',
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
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

  /// يجدول تذكيراً يومياً بمراجعة الحفظ في [hour]:[minute]
  /// (افتراضي ٢٠:٠٠)، يتكرر كل يوم. الضغط عليه يفتح الاختبار اليومي.
  Future<void> scheduleDailyReviewReminder({
    int hour = 20,
    int minute = 0,
  }) async {
    if (kIsWeb) return;
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const androidDetails = AndroidNotificationDetails(
      reviewChannelId,
      'تذكير مراجعة الحفظ',
      channelDescription: 'تذكير يومي بالآيات المستحقة للمراجعة قبل نسيانها',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    try {
      await _plugin.zonedSchedule(
        dailyReviewReminderId,
        'وقت مراجعة الحفظ',
        'لديك آيات قرب وقت مراجعتها قبل نسيانها — راجعها الآن',
        scheduled,
        const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: '/hifz/daily-review',
      );
    } catch (e) {
      debugPrint('Review reminder exact scheduling failed, falling back: $e');
      try {
        await _plugin.zonedSchedule(
          dailyReviewReminderId,
          'وقت مراجعة الحفظ',
          'لديك آيات قرب وقت مراجعتها قبل نسيانها — راجعها الآن',
          scheduled,
          const NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexact,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: '/hifz/daily-review',
        );
      } catch (_) {}
    }
  }

  /// يلغي تذكير المراجعة اليومي.
  Future<void> cancelDailyReviewReminder() async {
    await cancel(dailyReviewReminderId);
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
