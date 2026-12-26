package at.saos.miniclaw

import android.app.Notification
import android.net.Uri
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * Liest Benachrichtigungen: WhatsApp zum Vorlesen und Chats, SMS und Mails zum
 * Zusammenfassen, beides nur auf Zuruf. Von selbst nur "./todo ..." von der Person aus den Einstellungen.
 */
class WhatsAppListener : NotificationListenerService() {
    private class Message(val sender: String, val text: String, val time: Long)

    override fun onListenerConnected() {
        instance = this
        // Was kam, während der Dienst nicht lief.
        chats().forEach(::takeTodos)
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (isChat(sbn)) takeTodos(sbn)
    }

    private fun isChat(sbn: StatusBarNotification) = sbn.packageName == "com.whatsapp" && !isSummary(sbn)

    private fun isSummary(sbn: StatusBarNotification) =
        sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0

    private fun chats() = activeNotifications.filter(::isChat).sortedBy { it.postTime }

    private fun messages(notification: Notification): List<Message> {
        val extras = notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val history = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.filterIsInstance<Bundle>()
            ?.mapNotNull { message ->
                val text = message.getCharSequence("text") ?: return@mapNotNull null
                val sender = message.getCharSequence("sender") ?: title
                Message("$sender", "$text", message.getLong("time"))
            }
        if (!history.isNullOrEmpty()) return history
        val text = extras.getCharSequence(Notification.EXTRA_TEXT) ?: return emptyList()
        return listOf(Message(title, "$text", notification.`when`))
    }

    /** Wie [messages], dazu die Gruppe und bei Mails Betreff und Anfang. */
    private fun fullMessages(notification: Notification): List<Message> {
        val extras = notification.extras
        val group = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
        val long = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val found = messages(notification)
        if (long != null && found.size == 1) {
            val short = found.single()
            val text = if (long.startsWith(short.text)) long else "${short.text}. $long"
            return listOf(Message(short.sender, text, short.time))
        }
        return if (group.isNullOrBlank()) found
        else found.map { Message("${it.sender} (Gruppe $group)", it.text, it.time) }
    }

    /** Legt die Einträge in Dart an, auf demselben Weg wie der Haken im Widget. */
    private fun takeTodos(sbn: StatusBarNotification) {
        if (sbn.notification.extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)) return
        val allowed = HomeWidgetPlugin.getData(this).getString("todoSender", null)
        if (allowed.isNullOrBlank()) return

        // WhatsApp schickt den Verlauf bei jeder neuen Nachricht wieder mit.
        val store = getSharedPreferences("todos", MODE_PRIVATE)
        val seen = store.getStringSet("seen", null).orEmpty()
        val fresh = messages(sbn.notification).mapNotNull { message ->
            val todo = TODO.matchEntire(message.text.trim())?.groupValues?.get(1)
            val key = "${message.time} ${message.text}"
            if (todo == null || key in seen || !isSame(message.sender, allowed)) null else key to todo
        }
        if (fresh.isEmpty()) return
        val keys = (seen + fresh.map { it.first }).sortedBy { it.substringBefore(' ').toLong() }
        store.edit().putStringSet("seen", keys.takeLast(MAX_SEEN).toSet()).commit()
        for ((_, todo) in fresh) {
            val uri = Uri.Builder().scheme("miniclaw").authority("todo").appendQueryParameter("text", todo).build()
            HomeWidgetBackgroundIntent.getBroadcast(this, uri).send()
        }
    }

    /** "~Name" hat sich ein Unbekannter selbst gegeben. */
    private fun isSame(sender: String, allowed: String) =
        !sender.trim().startsWith("~") && plain(sender) == plain(allowed)

    /** Herzen im Kontaktnamen und "(2 Nachrichten)" dahinter stören nicht. */
    private fun plain(name: String): String {
        val trimmed = name.replace(COUNT, "").trim()
        return trimmed.lowercase().filter(Char::isLetterOrDigit).ifEmpty { trimmed }
    }

    companion object {
        private const val MAX_SEEN = 50
        private val COUNT = Regex("""\s*\(\d+ [^)]*\)$""")

        /** "./todo Milch", auch wie es die Handytastatur daraus macht: "/Todo", ". / To-do:". */
        private val TODO = Regex(
            """\.?\s*/\s*to-?do(?:\s*:\s*|\s+)(\S.*)""",
            setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL),
        )
        private var instance: WhatsAppListener? = null

        /** `null`, solange Android den Dienst nicht verbunden hat. */
        fun read(): List<String>? = instance?.run {
            chats().flatMap { messages(it.notification) }.map { "${it.sender}: ${it.text}" }
        }

        /** Alles Neue aus [apps], älteste zuerst. `null` wie bei [read]. */
        fun readAll(apps: List<String>): List<Map<String, Any>>? = instance?.run {
            activeNotifications
                .filter { it.packageName in apps && !isSummary(it) }
                .flatMap { sbn -> fullMessages(sbn.notification).map { sbn.packageName to it } }
                .sortedBy { (_, message) -> message.time }
                .map { (app, message) ->
                    mapOf("app" to app, "sender" to message.sender, "text" to message.text, "time" to message.time)
                }
        }
    }
}
