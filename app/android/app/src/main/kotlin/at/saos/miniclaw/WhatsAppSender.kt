package at.saos.miniclaw

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.accessibility.AccessibilityNodeInfo
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Schickt eine WhatsApp, die am Desktop bestätigt wurde. Entweder als Antwort
 * auf eine Benachrichtigung oder über den Chat: öffnen, prüfen, ob genau dieser
 * Text im Feld steht, dann auf Senden tippen.
 */
class WhatsAppSender(private val service: AccessibilityService) {
    private val main = Handler(Looper.getMainLooper())
    private val unlockWaiters = mutableListOf<MethodChannel.Result>()
    private var busy = false

    private val unlocked = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val waiters = unlockWaiters.toList()
            unlockWaiters.clear()
            // Kurz warten, bis der Sperrbildschirm wirklich weg ist.
            main.postDelayed({ waiters.forEach { it.success(null) } }, UNLOCK_MS)
        }
    }

    init {
        service.registerReceiver(unlocked, IntentFilter(Intent.ACTION_USER_PRESENT))
    }

    fun close() {
        service.unregisterReceiver(unlocked)
        main.removeCallbacksAndMessages(null)
    }

    /** `false`, wenn der Befehl nicht hierher gehört. */
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "canReply" -> result.success(WhatsAppListener.canReply(call.argument<String>("name")!!, isGroup(call)))
            "reply" -> result.success(
                WhatsAppListener.reply(call.argument<String>("name")!!, isGroup(call), call.argument<String>("text")!!),
            )
            "isLocked" -> result.success(isLocked())
            "awaitUnlock" -> if (isLocked()) unlockWaiters += result else result.success(null)
            "sendWhatsApp" -> send(call.argument<String>("number")!!, call.argument<String>("text")!!, result)
            else -> return false
        }
        return true
    }

    private fun isGroup(call: MethodCall) = call.argument<Boolean>("group") == true

    private fun isLocked() = service.getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private fun send(number: String, text: String, result: MethodChannel.Result) {
        if (busy) return result.error("busy", "Es wird gerade noch eine Nachricht gesendet", null)
        val uri = Uri.Builder().scheme("https").authority("wa.me").appendPath(number)
            .appendQueryParameter("text", text).build()
        try {
            service.startActivity(
                Intent(Intent.ACTION_VIEW, uri).setPackage(WHATSAPP).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        } catch (e: ActivityNotFoundException) {
            return result.error("app", "WhatsApp fehlt am Handy", null)
        }
        busy = true
        pressSend(text, SystemClock.elapsedRealtime() + OPEN_MS, result)
    }

    private fun pressSend(text: String, end: Long, result: MethodChannel.Result) {
        val root = service.rootInActiveWindow?.takeIf { it.packageName == WHATSAPP }
        val button = root?.find("send")
        // Nur wenn genau die bestätigte Nachricht dasteht.
        if (button != null && plain(root.find("entry")?.text) == plain(text)) {
            if (!button.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                return finish(result, "WhatsApp ließ sich nicht auf Senden tippen, nicht gesendet")
            }
            return confirmSent(text, SystemClock.elapsedRealtime() + SENT_MS, result)
        }
        if (SystemClock.elapsedRealtime() > end) {
            return finish(result, "Der Chat ging nicht auf, nicht gesendet. Hat der Kontakt WhatsApp?")
        }
        main.postDelayed({ pressSend(text, end, result) }, POLL_MS)
    }

    /** Nach dem Senden ist das Textfeld leer. */
    private fun confirmSent(text: String, end: Long, result: MethodChannel.Result) {
        val entry = service.rootInActiveWindow?.takeIf { it.packageName == WHATSAPP }?.find("entry")
        if (entry != null && plain(entry.text) != plain(text)) {
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
            return finish(result, null)
        }
        if (SystemClock.elapsedRealtime() > end) {
            return finish(result, "Nicht sicher, ob es geklappt hat. Bitte in WhatsApp nachsehen")
        }
        main.postDelayed({ confirmSent(text, end, result) }, POLL_MS)
    }

    private fun finish(result: MethodChannel.Result, error: String?) {
        busy = false
        if (error == null) result.success(null) else result.error("whatsapp", error, null)
    }

    private fun AccessibilityNodeInfo.find(id: String) =
        findAccessibilityNodeInfosByViewId("$WHATSAPP:id/$id").firstOrNull()

    private fun plain(text: CharSequence?) = text?.toString()?.replace(SPACES, " ")?.trim().orEmpty()

    private companion object {
        const val WHATSAPP = "com.whatsapp"
        const val UNLOCK_MS = 700L
        const val POLL_MS = 250L
        const val OPEN_MS = 15_000L
        const val SENT_MS = 5_000L
        val SPACES = Regex("""\s+""")
    }
}
