package at.saos.miniclaw

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceInfo
import android.media.AudioManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Sagt `audio.dart`, ob Kopfhörer dran sind und wann sie wegkommen. */
class HeadphonesChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "miniclaw/headphones")

    private val unplugged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = channel.invokeMethod("unplugged", null)
    }

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "connected") result.success(connected()) else result.notImplemented()
        }
        context.registerReceiver(unplugged, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
    }

    fun close() {
        channel.setMethodCallHandler(null)
        context.unregisterReceiver(unplugged)
    }

    private fun connected() = context.getSystemService(AudioManager::class.java)
        .getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { it.type in HEADPHONES }

    private companion object {
        /** Android unterscheidet bei Bluetooth nicht zwischen Kopfhörer, Box und Auto. */
        val HEADPHONES = setOf(
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        )
    }
}
