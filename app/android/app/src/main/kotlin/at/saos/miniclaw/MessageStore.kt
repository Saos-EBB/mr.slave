package at.saos.miniclaw

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Eine Nachricht aus einer Benachrichtigung. */
data class Message(val app: String, val sender: String, val text: String, val time: Long)

/**
 * Merkt sich Nachrichten einen Tag lang, auch wenn die Benachrichtigung schon
 * weg ist. Liegt nur im privaten Speicher der App.
 */
class MessageStore(context: Context) {
    private val prefs = context.getSharedPreferences("messages", Context.MODE_PRIVATE)

    @Synchronized
    fun add(messages: List<Message>) {
        val old = all()
        val merged = (old + messages).distinct().filter(::isRecent).sortedBy { it.time }.takeLast(MAX)
        if (merged == old) return
        val json = JSONArray(
            merged.map {
                JSONObject().put("app", it.app).put("sender", it.sender).put("text", it.text).put("time", it.time)
            },
        )
        prefs.edit().putString("all", json.toString()).apply()
    }

    /** Älteste zuerst. */
    @Synchronized
    fun all(): List<Message> {
        val json = JSONArray(prefs.getString("all", "[]"))
        return (0 until json.length()).map(json::getJSONObject)
            .map { Message(it.getString("app"), it.getString("sender"), it.getString("text"), it.getLong("time")) }
            .filter(::isRecent)
    }

    private fun isRecent(message: Message) = message.time > System.currentTimeMillis() - KEEP_MS

    private companion object {
        const val KEEP_MS = 24 * 60 * 60 * 1000L
        const val MAX = 200
    }
}
