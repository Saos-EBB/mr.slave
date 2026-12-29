package at.saos.miniclaw

import android.app.Notification
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * Liest Chats, SMS und Mails aus den Benachrichtigungen und merkt sie sich einen
 * Tag lang zum Vorlesen und Zusammenfassen. Von selbst handelt miniclaw nur bei "./todo ..." von der Person aus den Einstellungen.
 */
class WhatsAppListener : NotificationListenerService() {
    private val store by lazy { MessageStore(this) }

    override fun onListenerConnected() {
        instance = this
        // Was kam, während der Dienst nicht lief.
        chats().forEach(::takeTodos)
        store.add(active())
        onMessages?.invoke()
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (isChat(sbn)) takeTodos(sbn)
        if (isMessage(sbn)) {
            store.add(fullMessages(sbn))
            onMessages?.invoke()
        }
    }

    private fun isChat(sbn: StatusBarNotification) = sbn.packageName == "com.whatsapp" && !isSummary(sbn)

    private fun isSummary(sbn: StatusBarNotification) =
        sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0

    /** Anrufe und "Suche nach neuen Nachrichten" bleiben stehen und zählen nicht. */
    private fun isMessage(sbn: StatusBarNotification) =
        sbn.packageName in APPS && !isSummary(sbn) && sbn.notification.flags and Notification.FLAG_ONGOING_EVENT == 0

    /** Was gerade als Benachrichtigung dasteht. */
    private fun active() = activeNotifications.filter(::isMessage).flatMap(::fullMessages)

    private fun chats() = activeNotifications.filter(::isChat).sortedBy { it.postTime }

    private fun messages(sbn: StatusBarNotification): List<Message> {
        val notification = sbn.notification
        val app = sbn.packageName
        val extras = notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val history = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.filterIsInstance<Bundle>()
            ?.mapNotNull { message ->
                val text = message.getCharSequence("text") ?: return@mapNotNull null
                val sender = message.getCharSequence("sender") ?: title
                Message(app, "$sender", "$text", message.getLong("time"))
            }
        if (!history.isNullOrEmpty()) return history
        val text = extras.getCharSequence(Notification.EXTRA_TEXT) ?: return emptyList()
        return listOf(Message(app, title, "$text", notification.`when`.takeIf { it > 0 } ?: sbn.postTime))
    }

    /** Wie [messages], dazu die Gruppe und bei Mails Betreff und Anfang. */
    private fun fullMessages(sbn: StatusBarNotification): List<Message> {
        val extras = sbn.notification.extras
        // "Ball (3 Nachrichten)" ist dieselbe Gruppe wie "Ball".
        val group = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.replace(COUNT, "")
        val long = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val found = messages(sbn)
        if (long != null && found.size == 1) {
            val short = found.single()
            val text = if (long.startsWith(short.text)) long else "${short.text}. $long"
            return listOf(short.copy(text = text))
        }
        return if (group.isNullOrBlank()) found
        else found.map { it.copy(sender = "${it.sender} (Gruppe $group)") }
    }

    /** Legt die Einträge in Dart an, auf demselben Weg wie der Haken im Widget. */
    private fun takeTodos(sbn: StatusBarNotification) {
        if (sbn.notification.extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)) return
        val allowed = HomeWidgetPlugin.getData(this).getString("todoSender", null)
        if (allowed.isNullOrBlank()) return

        // WhatsApp schickt den Verlauf bei jeder neuen Nachricht wieder mit.
        val store = getSharedPreferences("todos", MODE_PRIVATE)
        val seen = store.getStringSet("seen", null).orEmpty()
        val fresh = messages(sbn).mapNotNull { message ->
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

    /** Der Knopf "Antworten" bei genau dieser Person oder, mit [group], genau dieser Gruppe. */
    private fun replyAction(name: String, group: Boolean): Notification.Action? = chats().lastOrNull {
        val extras = it.notification.extras
        val title = if (group) Notification.EXTRA_CONVERSATION_TITLE else Notification.EXTRA_TITLE
        extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION) == group &&
            isSame(extras.getCharSequence(title)?.toString().orEmpty(), name)
    }?.notification?.actions?.firstOrNull { action -> action.remoteInputs?.any { it.allowFreeFormInput } == true }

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

        /** WhatsApp, Telegram, SMS und Gmail, wie `MessageApp` in Dart. */
        private val APPS = setOf(
            "com.whatsapp",
            "org.telegram.messenger",
            "com.samsung.android.messaging",
            "com.google.android.gm",
        )

        /** Meldet dem Empfänger für den Desktop, dass etwas Neues da ist. */
        var onMessages: (() -> Unit)? = null

        fun canReply(name: String, group: Boolean) = instance?.replyAction(name, group) != null

        /** `false`, wenn die Benachrichtigung inzwischen weg ist. Dann ging nichts raus. */
        fun reply(name: String, group: Boolean, text: String): Boolean {
            val service = instance ?: return false
            val action = service.replyAction(name, group) ?: return false
            val inputs = action.remoteInputs
            val intent = Intent()
            RemoteInput.addResultsToIntent(
                inputs,
                intent,
                Bundle().apply { inputs.filter { it.allowFreeFormInput }.forEach { putCharSequence(it.resultKey, text) } },
            )
            return try {
                action.actionIntent.send(service, 0, intent)
                true
            } catch (_: PendingIntent.CanceledException) {
                false
            }
        }

        /**
         * Nachrichten vom letzten Tag, älteste zuerst. "new" heißt: Die
         * Benachrichtigung steht noch da. `null`, solange Android den Dienst
         * nicht verbunden hat.
         */
        fun read(): List<Map<String, Any>>? = instance?.run {
            val active = active()
            store.add(active)
            store.all().map {
                mapOf("app" to it.app, "sender" to it.sender, "text" to it.text, "time" to it.time, "new" to (it in active))
            }
        }
    }
}
