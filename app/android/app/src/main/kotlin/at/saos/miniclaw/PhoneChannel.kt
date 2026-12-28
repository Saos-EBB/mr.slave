package at.saos.miniclaw

import android.Manifest
import android.app.Activity
import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.provider.AlarmClock
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Führt aus, was `phone.dart` verlangt. Ohne [activity] kommt der Befehl vom
 * Desktop, dann kann niemand nach einem Recht gefragt werden.
 */
class PhoneChannel(private val context: Context, private val activity: Activity?) : MethodChannel.MethodCallHandler {
    private class Pending(val result: MethodChannel.Result, val denied: String, val run: () -> Any?)

    private var pending: Pending? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "contacts" -> withPermission(
                Manifest.permission.READ_CONTACTS,
                "Dafür braucht miniclaw Zugriff auf die Kontakte",
                result,
                ::readContacts,
            )
            "allowStorage" -> withPermission(
                Manifest.permission.READ_EXTERNAL_STORAGE,
                "Dafür braucht miniclaw Zugriff auf den Speicher",
                result,
            ) { null }
            "messages" -> messages(result)
            "allowNotifications" -> result.success(allowNotifications())
            "openUrl" -> start(
                result,
                Intent(Intent.ACTION_VIEW, Uri.parse(call.argument("url"))).setPackage(call.argument("app")),
            )
            "openApp" -> start(
                result,
                context.packageManager.getLaunchIntentForPackage(call.argument<String>("app")!!),
            )
            "playSearch" -> start(
                result,
                Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
                    .setPackage(call.argument("app"))
                    .putExtra(SearchManager.QUERY, call.argument<String>("query")),
            )
            "mediaKey" -> {
                pressMediaKey(call.argument<Int>("code")!!)
                result.success(null)
            }
            "dial" -> start(result, Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", call.argument("number"), null)))
            // Nur vom Desktop, dort ist der Anruf schon bestätigt.
            "call" -> withPermission(
                Manifest.permission.CALL_PHONE,
                "Dafür braucht miniclaw das Recht, anzurufen",
                result,
            ) {
                open(Intent(Intent.ACTION_CALL, Uri.fromParts("tel", call.argument("number"), null)))
                null
            }
            "setAlarm" -> start(
                result,
                Intent(AlarmClock.ACTION_SET_ALARM)
                    .putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hour"))
                    .putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minute"))
                    .putExtra(AlarmClock.EXTRA_SKIP_UI, true),
            )
            "setTimer" -> start(
                result,
                Intent(AlarmClock.ACTION_SET_TIMER)
                    .putExtra(AlarmClock.EXTRA_LENGTH, call.argument<Int>("seconds"))
                    .putExtra(AlarmClock.EXTRA_SKIP_UI, true),
            )
            else -> result.notImplemented()
        }
    }

    private fun pressMediaKey(code: Int) {
        val audio = context.getSystemService(AudioManager::class.java)
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    private fun open(intent: Intent) =
        context.startActivity(if (activity == null) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) else intent)

    private fun start(result: MethodChannel.Result, intent: Intent?) {
        try {
            open(intent ?: throw ActivityNotFoundException())
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("app", "Die App dafür fehlt am Handy", null)
        }
    }

    /** Fragt nach [permission], wenn es fehlt, und macht danach mit [run] weiter. */
    private fun withPermission(permission: String, denied: String, result: MethodChannel.Result, run: () -> Any?) {
        if (context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            return result.success(run())
        }
        if (activity == null) return result.error("permission", "$denied. Bitte einmal am Handy erlauben", null)
        pending?.let { it.result.error("permission", it.denied, null) }
        pending = Pending(result, denied, run)
        activity.requestPermissions(arrayOf(permission), PERMISSION_REQUEST)
    }

    fun onPermissionResult(requestCode: Int, results: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        val asked = pending ?: return
        pending = null
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            asked.result.success(asked.run())
        } else {
            asked.result.error("permission", asked.denied, null)
        }
    }

    private fun readContacts(): List<Map<String, String>> {
        val columns = arrayOf(Phone.DISPLAY_NAME, Phone.NORMALIZED_NUMBER, Phone.NUMBER)
        // Standardnummer und Handynummer zuerst, `phone.dart` nimmt die erste.
        val order = "${Phone.IS_SUPER_PRIMARY} DESC, ${Phone.TYPE} = ${Phone.TYPE_MOBILE} DESC"
        val contacts = mutableListOf<Map<String, String>>()
        context.contentResolver.query(Phone.CONTENT_URI, columns, null, null, order)?.use {
            while (it.moveToNext()) {
                val name = it.getString(0) ?: continue
                val number = it.getString(1) ?: it.getString(2) ?: continue
                contacts += mapOf("name" to name, "number" to number)
            }
        }
        return contacts
    }

    /** Öffnet die Einstellung, wenn der Zugriff auf Benachrichtigungen fehlt. */
    private fun allowNotifications(): Boolean {
        val listener = ComponentName(context, WhatsAppListener::class.java)
        val allowed = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            ?.split(":")?.any { ComponentName.unflattenFromString(it) == listener } ?: false
        if (!allowed) open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        return allowed
    }

    private fun messages(result: MethodChannel.Result) {
        if (!allowNotifications()) return result.success(null)
        val messages = WhatsAppListener.read()
            ?: return result.error("whatsapp", "Die Nachrichten sind noch nicht bereit, bitte gleich nochmal", null)
        result.success(messages)
    }

    private companion object {
        const val PERMISSION_REQUEST = 4713
    }
}
