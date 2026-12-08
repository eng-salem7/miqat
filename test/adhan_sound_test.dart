import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/core/services/notification_service.dart';

/// Guards the Adhan-sound fixes:
/// - Android channel was bumped to v4 (v3 was created on devices before
///   adhan.mp3 existed, so Android kept it soundless forever).
/// - adhan.mp3 is real mono audio (the old file was out-of-phase stereo:
///   a mono downmix lost ~15 dB and phone speakers play mono).
/// - iOS has adhan.caf bundled (it was referenced but missing entirely).
/// - Exact-alarm permission is declared and requested (Android 12+).
void main() {
  group('Adhan sound', () {
    test('Android adhan channel is v4, not the frozen soundless v3', () {
      expect(NotificationService.adhanChannelId, 'miqat_adhan_channel_v4');
      expect(NotificationService.adhanChannelId, isNot('miqat_adhan_channel_v3'));
    });

    test('adhan.mp3 exists, is non-trivial and mono (no phase cancellation)', () {
      final file = File('android/app/src/main/res/raw/adhan.mp3');
      expect(file.existsSync(), isTrue, reason: 'adhan.mp3 must be in res/raw');
      final bytes = file.readAsBytesSync();
      expect(bytes.length, greaterThan(100 * 1024));

      // Skip an ID3v2 tag if present, then read the first MPEG frame header.
      var offset = 0;
      if (bytes.length > 10 &&
          bytes[0] == 0x49 &&
          bytes[1] == 0x44 &&
          bytes[2] == 0x33) {
        final size = ((bytes[6] & 0x7F) << 21) |
            ((bytes[7] & 0x7F) << 14) |
            ((bytes[8] & 0x7F) << 7) |
            (bytes[9] & 0x7F);
        offset = 10 + size;
      }
      expect(bytes[offset], 0xFF, reason: 'first MP3 frame sync byte');
      expect(bytes[offset + 1] & 0xE0, 0xE0, reason: 'first MP3 frame sync bits');
      // Channel mode lives in bits 6-7 of the 4th header byte: 3 = single
      // channel (mono). Stereo/joint-stereo here reintroduces the old bug:
      // the previous file's channels were near-inverted, so any mono
      // playback path (phone loudspeaker) heard almost nothing.
      final channelMode = (bytes[offset + 3] >> 6) & 0x3;
      expect(channelMode, 3, reason: 'adhan.mp3 must be mono');
    });

    test('iOS adhan.caf exists, is a CAF file and short enough for iOS', () {
      // iOS notification sounds must be under 30 seconds.
      final file = File('ios/Runner/adhan.caf');
      expect(file.existsSync(), isTrue, reason: 'adhan.caf must be in ios/Runner');
      final bytes = file.readAsBytesSync();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'caff');
      // 29 s of 22.05 kHz 16-bit mono PCM is ~1.28 MB.
      expect(bytes.length, greaterThan(100 * 1024));
      expect(bytes.length, lessThan(2 * 1024 * 1024));
    });

    test('iOS adhan.caf is registered in the Xcode project resources', () {
      final pbxproj =
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(pbxproj, contains('adhan.caf in Resources'));
      expect(pbxproj, contains('audio.caf'));
    });

    test('Android manifest declares the exact-alarm permission', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('SCHEDULE_EXACT_ALARM'));
      expect(manifest, contains('POST_NOTIFICATIONS'));
    });

    test('NotificationService requests/checks the exact-alarm permission', () {
      final source =
          File('lib/core/services/notification_service.dart').readAsStringSync();
      expect(source, contains('canScheduleExactNotifications'));
      expect(source, contains('requestExactAlarmsPermission'));
      expect(source, contains("sound: 'adhan.caf'"));
      expect(source, contains("RawResourceAndroidNotificationSound('adhan')"));
    });
  });
}
