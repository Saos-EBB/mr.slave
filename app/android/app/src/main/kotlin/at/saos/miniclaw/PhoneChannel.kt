package at.saos.miniclaw

import android.Manifest
import android.app.Activity
import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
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

/** Führt aus, was `phone.dart` verlangt. */
class PhoneChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var pendingContacts: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "contacts" -> contacts(result)
            "whatsAppMessages" -> fromNotifications(result) { WhatsAppListener.read() }
            "messages" -> fromNotifications(result) { WhatsAppListener.readAll(call.argument("apps")!!) }
            "allowNotifications" -> result.success(allowNotifications())
            "openUrl" -> start(
                result,
                Intent(Intent.ACTION_VIEW, Uri.parse(call.argument("url"))).setPackage(call.argument("app")),
            )
            "openApp" -> start(
                result,
                activity.packageManager.getLaunchIntentForPackage(call.argument<String>("app")!!),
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
        val audio = activity.getSystemService(AudioManager::class.java)
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    private fun start(result: MethodChannel.Result, intent: Intent?) {
        try {
            activity.startActivity(intent ?: throw ActivityNotFoundException())
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("app", "Die App dafür fehlt am Handy", null)
        }
    }

    private fun contacts(result: MethodChannel.Result) {
        if (activity.checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED) {
            return result.success(readContacts())
        }
        pendingContacts?.let(::denied)
        pendingContacts = result
        activity.requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), CONTACTS_REQUEST)
    }

    fun onPermissionResult(requestCode: Int, results: IntArray) {
        if (requestCode != CONTACTS_REQUEST) return
        val result = pendingContacts ?: return
        pendingContacts = null
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) result.success(readContacts()) else denied(result)
    }

    private fun denied(result: MethodChannel.Result) =
        result.error("contacts", "Dafür braucht miniclaw Zugriff auf die Kontakte", null)

    private fun readContacts(): List<Map<String, String>> {
        val columns = arrayOf(Phone.DISPLAY_NAME, Phone.NORMALIZED_NUMBER, Phone.NUMBER)
        // Standardnummer und Handynummer zuerst, `phone.dart` nimmt die erste.
        val order = "${Phone.IS_SUPER_PRIMARY} DESC, ${Phone.TYPE} = ${Phone.TYPE_MOBILE} DESC"
        val contacts = mutableListOf<Map<String, String>>()
        activity.contentResolver.query(Phone.CONTENT_URI, columns, null, null, order)?.use {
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
        val listener = ComponentName(activity, WhatsAppListener::class.java)
        val allowed = Settings.Secure.getString(activity.contentResolver, "enabled_notification_listeners")
            ?.split(":")?.any { ComponentName.unflattenFromString(it) == listener } ?: false
        if (!allowed) activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        return allowed
    }

    private fun fromNotifications(result: MethodChannel.Result, read: () -> List<Any>?) {
        if (!allowNotifications()) return result.success(null)
        val messages = read()
            ?: return result.error("whatsapp", "Die Nachrichten sind noch nicht bereit, bitte gleich nochmal", null)
        result.success(messages)
    }

    private companion object {
        const val CONTACTS_REQUEST = 4713
    }
}
