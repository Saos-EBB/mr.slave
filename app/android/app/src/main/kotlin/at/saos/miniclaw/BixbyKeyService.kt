package at.saos.miniclaw

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.Intent
import android.os.PowerManager
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import java.io.IOException
import java.util.Locale
import kotlin.concurrent.thread

/**
 * Macht aus der Bixby-Taste die Sprechtaste und hält den Empfänger für den
 * Desktop am Laufen.
 *
 * Samsung schickt die Taste fest an Bixby, keine andere App bekommt sie. Ist
 * Bixby deaktiviert, meldet Android jeden Druck im Systemprotokoll, und nur
 * diese Zeile sucht der Dienst. Dafür braucht die App einmal per adb das Recht
 * `READ_LOGS`. Gespeichert oder verschickt wird nichts.
 *
 * Als Bedienungshilfe hält Android den Dienst am Leben, ohne
 * Dauerbenachrichtigung. Vom Bildschirm sieht er nur WhatsApp, und das liest
 * nur [WhatsAppSender] beim Senden. Tasten bekommt er nicht.
 */
class BixbyKeyService : AccessibilityService() {
    @Volatile
    private var running = false

    @Volatile
    private var logcat: Process? = null
    private var lastLine = 0L
    private var remote: RemoteEngine? = null

    override fun onServiceConnected() {
        if (running) return
        running = true
        remote = RemoteEngine(this)
        thread(name = "bixby-key", isDaemon = true) {
            while (running) {
                try {
                    watchLog()
                } catch (_: IOException) {
                    // logcat ist weg, gleich nochmal.
                }
                if (running) SystemClock.sleep(RESTART_MS)
            }
        }
    }

    override fun onDestroy() {
        running = false
        logcat?.destroy()
        remote?.close()
        remote = null
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) = Unit

    override fun onInterrupt() = Unit

    private fun watchLog() {
        // Nur ab jetzt, sonst zählen alte Drücke nochmal.
        val now = String.format(Locale.ROOT, "%.3f", System.currentTimeMillis() / 1000.0)
        val process = ProcessBuilder(
            "logcat", "-b", "system", "-v", "raw", "-T", now, "ActivityManager:W", "*:S",
        ).redirectErrorStream(true).start()
        logcat = process
        try {
            process.inputStream.bufferedReader().forEachLine { line ->
                if (line.startsWith("Unable to start service") && BIXBY_KEY in line) onKeyLine()
            }
        } finally {
            process.destroy()
        }
    }

    /** Drücken, Halten und Loslassen ergeben je eine Zeile, zählen aber einmal. */
    private fun onKeyLine() {
        val now = SystemClock.elapsedRealtime()
        val samePress = now - lastLine < SAME_PRESS_MS
        lastLine = now
        if (samePress || isLocked()) return
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(MainActivity.ACTION_TALK)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun isLocked() =
        !getSystemService(PowerManager::class.java).isInteractive ||
            getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private companion object {
        const val BIXBY_KEY = "com.samsung.android.bixby.WinkService"
        const val SAME_PRESS_MS = 1000L
        const val RESTART_MS = 5000L
    }
}
