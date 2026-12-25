package at.saos.miniclaw

import android.app.Notification
import android.os.Bundle
import android.service.notification.NotificationListenerService

/**
 * Liest WhatsApp nur auf Zuruf aus den gerade sichtbaren Benachrichtigungen.
 * Speichert nichts und reagiert nicht auf neue.
 */
class WhatsAppListener : NotificationListenerService() {
    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    private fun messages(): List<String> = activeNotifications
        .filter { it.packageName == "com.whatsapp" }
        .filter { it.notification.flags and Notification.FLAG_GROUP_SUMMARY == 0 }
        .sortedBy { it.postTime }
        .flatMap { texts(it.notification.extras) }

    private fun texts(extras: Bundle): List<String> {
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val history = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.filterIsInstance<Bundle>()
            ?.mapNotNull { message ->
                message.getCharSequence("text")?.let { "${message.getCharSequence("sender") ?: title}: $it" }
            }
        if (!history.isNullOrEmpty()) return history
        val text = extras.getCharSequence(Notification.EXTRA_TEXT) ?: return emptyList()
        return listOf("$title: $text")
    }

    companion object {
        private var instance: WhatsAppListener? = null

        /** `null`, solange Android den Dienst nicht verbunden hat. */
        fun read(): List<String>? = instance?.messages()
    }
}
