package com.naveen.workstation.workstation

import android.content.Context
import android.media.AudioManager
import android.os.SystemClock
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and a tiny "workstation/media" channel used by Standby
 * mode to control whatever is playing on the phone (Spotify, YouTube Music…).
 * It dispatches standard media key events to the active media session, which
 * needs no special permission.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "workstation/media").setMethodCallHandler { call, result ->
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            when (call.method) {
                "key" -> {
                    val code = when (call.argument<String>("action")) {
                        "play_pause" -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                        "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
                        "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
                        else -> null
                    }
                    if (code == null) {
                        result.error("bad_action", "Unknown action", null)
                    } else {
                        val now = SystemClock.uptimeMillis()
                        audio.dispatchMediaKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_DOWN, code, 0))
                        audio.dispatchMediaKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_UP, code, 0))
                        result.success(true)
                    }
                }
                "volume" -> {
                    val dir = if (call.argument<String>("dir") == "up") AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER
                    audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, dir, AudioManager.FLAG_SHOW_UI)
                    result.success(true)
                }
                "isPlaying" -> result.success(audio.isMusicActive)
                else -> result.notImplemented()
            }
        }
    }
}
