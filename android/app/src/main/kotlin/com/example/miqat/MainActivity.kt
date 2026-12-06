package com.example.miqat

import android.content.Intent
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    // قناة حزمة التعرف الصوتي العربية: تفتح صفحة تنزيل حزمة اللغة
    // دون نت في إعدادات النظام (الإدخال الصوتي)، لأن أندرويد لا
    // يسمح لتطبيق خارجي بتنزيل الحزمة أو تثبيتها مباشرة.
    // الطرف الآخر: ArabicSpeechPackService (miqat/speech_pack).
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "miqat/speech_pack",
    ).setMethodCallHandler { call, result ->
      if (call.method == "openVoiceInputSettings") {
        try {
          startActivity(Intent(Settings.ACTION_VOICE_INPUT_SETTINGS))
          result.success(true)
        } catch (e: Exception) {
          result.success(false)
        }
      } else {
        result.notImplemented()
      }
    }
  }
}
