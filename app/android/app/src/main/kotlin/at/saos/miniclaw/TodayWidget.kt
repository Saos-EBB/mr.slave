package at.saos.miniclaw

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Zeigt, was heute offen ist. Die Daten schreibt `home_screen.dart`. */
class TodayWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val today = LocalDate.now(ZoneId.of("Europe/Vienna"))
        val days = JSONObject(widgetData.getString("days", null) ?: "{}")
        val views = render(context, today, days.optJSONArray(today.toString()))
        appWidgetIds.forEach { appWidgetManager.updateAppWidget(it, views) }
    }

    private fun render(context: Context, today: LocalDate, entries: JSONArray?): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_today)
        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )
        views.setTextViewText(R.id.widget_day, today.format(DAY_FORMAT))
        views.removeAllViews(R.id.widget_rows)

        val count = entries?.length() ?: 0
        for (i in 0 until minOf(count, MAX_ROWS)) {
            views.addView(R.id.widget_rows, row(context, entries!!.getJSONObject(i)))
        }
        val hint = when {
            // Kein Eintrag für den Tag: Die App war länger als 14 Tage zu.
            entries == null -> "App öffnen zum Aktualisieren"
            count == 0 -> "Alles erledigt"
            count > MAX_ROWS -> "+ ${count - MAX_ROWS} weitere"
            else -> null
        }
        views.setTextViewText(R.id.widget_hint, hint ?: "")
        views.setViewVisibility(R.id.widget_hint, if (hint == null) View.GONE else View.VISIBLE)
        return views
    }

    private fun row(context: Context, entry: JSONObject): RemoteViews {
        val title = entry.getString("title")
        return RemoteViews(context.packageName, R.layout.widget_row).apply {
            setTextViewText(R.id.row_title, title)
            setTextViewText(R.id.row_details, entry.getString("details"))
            setContentDescription(R.id.row_done, "$title erledigt")
            setOnClickPendingIntent(
                R.id.row_done,
                HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse(entry.getString("done"))),
            )
        }
    }

    private companion object {
        const val MAX_ROWS = 8
        val DAY_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("EEEE, d.M.", Locale.GERMAN)
    }
}
