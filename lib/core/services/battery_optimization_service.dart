import 'package:permission_handler/permission_handler.dart';

class BatteryOptimizationService {
  BatteryOptimizationService._();

  static Future<bool> isExempt() async {
    final status = await Permission.ignoreBatteryOptimizations.status;
    return status.isGranted;
  }

  /// Opens the system dialog asking the user to exclude Miqat from battery optimization.
  static Future<void> requestExemption() async {
    await Permission.ignoreBatteryOptimizations.request();
    await Permission.scheduleExactAlarm.request();
  }
}
