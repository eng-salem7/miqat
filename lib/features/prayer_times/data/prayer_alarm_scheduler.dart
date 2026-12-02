import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/notification_service.dart';
import '../domain/prayer_slot.dart';
import 'adhan_calculator.dart';
import 'prayer_preferences_service.dart';

const int _refreshAlarmId = 1001;
const int _scheduleWindowDays = 7;

/// Dynamically schedules exact Adhan alarms and post-prayer reminders for a rolling 7-day window.
///
/// Dual-reliability architecture:
/// 1. Direct OS-level scheduling via `flutter_local_notifications.zonedSchedule(exactAllowWhileIdle)`.
/// 2. Redundant AndroidAlarmManager wake-up callbacks.
/// 3. Background periodic refresh every 2 days so the 7-day window continuously rolls forward
///    even if the user doesn't open the app for months.
class PrayerAlarmScheduler {
  PrayerAlarmScheduler({AdhanCalculator? calculator})
      : _calculator = calculator;

  final AdhanCalculator? _calculator;

  /// Recalculates and schedules prayer times for the next 7 days based on user preferences.
  Future<void> schedule7DayPrayerAlarms({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final notificationService = NotificationService.instance;
    await notificationService.init();

    // Cancel old alarms for the 7-day window
    for (var offset = 0; offset < _scheduleWindowDays; offset++) {
      for (final prayer in PrayerName.values) {
        final adhanId = _notificationId(offset, prayer.index, isReminder: false);
        final reminderId = _notificationId(offset, prayer.index, isReminder: true);
        try {
          await notificationService.cancel(adhanId);
          await notificationService.cancel(reminderId);
          await AndroidAlarmManager.cancel(
            _alarmId(today.add(Duration(days: offset)), prayer, postPrayer: false),
          );
          await AndroidAlarmManager.cancel(
            _alarmId(today.add(Duration(days: offset)), prayer, postPrayer: true),
          );
        } catch (_) {}
      }
    }

    // Read current user prayer toggle settings & calculation settings (Al-Mosally adjustments)
    final prayerSettings = await PrayerPreferencesService.getAllPrayerSettings();
    final activeCalculator = _calculator ?? await PrayerPreferencesService.getCalculator();

    // Schedule next 7 days
    for (var offset = 0; offset < _scheduleWindowDays; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      final prayers = activeCalculator.prayersOn(day);

      for (final slot in prayers) {
        // Sunrise does not have Adhan audio alarms or post-prayer reminders
        if (!slot.name.isAdhanPrayer) continue;

        // Verify prayer is enabled in user settings
        final isEnabled = prayerSettings[slot.name] ?? true;
        if (!isEnabled) continue;

        final adhanNotificationId = _notificationId(offset, slot.name.index, isReminder: false);
        final reminderNotificationId = _notificationId(offset, slot.name.index, isReminder: true);

        // 1. Schedule exact Adhan notification with custom sound
        if (slot.time.isAfter(current)) {
          await notificationService.schedulePrayerAdhan(
            id: adhanNotificationId,
            prayerName: slot.name.arabicName,
            scheduledTime: slot.time,
          );

          // Redundant wake-lock alarm via AndroidAlarmManager
          await _scheduleIfFuture(
            id: _alarmId(day, slot.name, postPrayer: false),
            at: slot.time,
            now: current,
          );
        }

        // 2. Schedule post-prayer reminder 15 minutes later
        final reminderTime = slot.time.add(
          const Duration(minutes: AppConstants.postPrayerDelayMinutes),
        );
        if (reminderTime.isAfter(current)) {
          await notificationService.schedulePostPrayerReminder(
            id: reminderNotificationId,
            prayerName: slot.name.arabicName,
            scheduledTime: reminderTime,
          );

          await _scheduleIfFuture(
            id: _alarmId(day, slot.name, postPrayer: true),
            at: reminderTime,
            now: current,
          );
        }
      }
    }
  }

  /// Alias for backward compatibility.
  Future<void> rescheduleAll({DateTime? now}) => schedule7DayPrayerAlarms(now: now);

  /// Registers a periodic background task to run every 2 days and recalculate
  /// the rolling 7-day schedule, ensuring alarms never run out even when closed.
  Future<void> ensurePeriodicRefresh() async {
    await AndroidAlarmManager.periodic(
      const Duration(days: 2),
      _refreshAlarmId,
      refreshAlarmCallback,
      wakeup: true,
      exact: false,
      rescheduleOnReboot: true,
    );
  }

  Future<void> _scheduleIfFuture({
    required int id,
    required DateTime at,
    required DateTime now,
  }) async {
    if (!at.isAfter(now)) return;
    try {
      await AndroidAlarmManager.oneShotAt(
        at,
        id,
        prayerAlarmCallback,
        exact: true,
        wakeup: true,
        allowWhileIdle: true,
        rescheduleOnReboot: true,
      );
    } catch (e) {
      debugPrint('AndroidAlarmManager exact alarm failed, fallback to inexact: $e');
      try {
        await AndroidAlarmManager.oneShotAt(
          at,
          id,
          prayerAlarmCallback,
          exact: false,
          wakeup: true,
          rescheduleOnReboot: true,
        );
      } catch (_) {}
    }
  }

  /// Calculates a collision-free notification ID for the 7-day schedule.
  static int _notificationId(int dayOffset, int prayerIndex, {required bool isReminder}) {
    return (dayOffset * 20) + (isReminder ? 10 : 0) + prayerIndex;
  }
}

int _alarmId(DateTime day, PrayerName prayer, {required bool postPrayer}) {
  final ymd = day.year * 10000 + day.month * 100 + day.day;
  return ymd * 20 + prayer.index * 2 + (postPrayer ? 1 : 0);
}

/// Triggered by AndroidAlarmManager if exact alarm fires in a background isolate.
@pragma('vm:entry-point')
void prayerAlarmCallback(int id) async {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService.instance;
  await notifications.init();

  final isPostPrayer = (id % 2) == 1;
  final prayerIndex = ((id % 20) ~/ 2);
  if (prayerIndex >= PrayerName.values.length) return;
  final prayer = PrayerName.values[prayerIndex];

  // Verify prayer is enabled in SharedPreferences
  try {
    final prefs = await SharedPreferences.getInstance();
    final isEnabled = prefs.getBool(prayer.preferenceKey) ?? true;
    if (!isEnabled) return;
  } catch (_) {}

  if (isPostPrayer) {
    await notifications.showPostPrayerReminder(id: id, prayerName: prayer.arabicName);
  } else {
    if (prayer.isAdhanPrayer) {
      await notifications.showAdhan(id: id, prayerName: prayer.arabicName);
    }
  }
}

/// Background callback for periodic 2-day refresh.
@pragma('vm:entry-point')
void refreshAlarmCallback() async {
  WidgetsFlutterBinding.ensureInitialized();
  final scheduler = PrayerAlarmScheduler();
  await scheduler.schedule7DayPrayerAlarms();
}
