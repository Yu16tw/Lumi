package com.lumi.academy.lumi

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Home screen widget: how many notices are left today, the companion with a gentle line,
 * a button that completes the next one (through the app), and shortcuts. The app writes ready-made texts for the coming
 * days (see lib/core/home_widget.dart), so the widget is right after midnight without
 * starting the app. Titles only appear when the user switched that on: a home screen is seen by others.
 */
class LumiWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, views(context)) }
        atMidnight(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_NEW_DAY) refresh(context)
    }

    override fun onDisabled(context: Context) {
        alarms(context).cancel(newDay(context))
    }

    companion object {
        const val EXTRA_OPEN = "lumi.open"
        private const val ACTION_NEW_DAY = "com.lumi.academy.lumi.widget.NEW_DAY"
        private const val FILE = "lumi_widget"
        private const val KEY = "json"

        fun store(context: Context, json: String) {
            context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putString(KEY, json).apply()
        }

        /** Redraws every placed widget; returns how many there are. */
        fun refresh(context: Context): Int {
            val manager = AppWidgetManager.getInstance(context) ?: return 0
            val ids = manager.getAppWidgetIds(ComponentName(context, LumiWidget::class.java))
            if (ids.isNotEmpty()) {
                manager.updateAppWidget(ids, views(context))
                atMidnight(context)
            }
            return ids.size
        }

        private fun views(context: Context): RemoteViews {
            val saved = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(KEY, null)
            val data = runCatching { JSONObject(saved ?: "{}") }.getOrDefault(JSONObject())
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            val day = data.optJSONObject("days")?.optJSONObject(today)
            val title = day?.optString("title").orEmpty().ifEmpty { context.getString(R.string.widget_title) }
            val line = day?.optString("line").orEmpty().ifEmpty { context.getString(R.string.widget_line) }
            // a friend for the day; older saved texts only know one for all days
            val who = day?.optString("friend").orEmpty().ifEmpty { data.optString("friend") }
            val whoName = day?.optString("friendName").orEmpty().ifEmpty { data.optString("friendName") }
            val next = day?.optString("next").orEmpty()
            return RemoteViews(context.packageName, R.layout.lumi_widget).apply {
                setTextViewText(R.id.widget_title, title)
                setTextViewText(R.id.widget_line, line)
                setImageViewResource(R.id.widget_friend, friend(context, who))
                setContentDescription(R.id.widget_friend, whoName)
                // with something open the first button completes it, else the second shortcut shows
                setViewVisibility(R.id.widget_done, if (next.isEmpty()) View.GONE else View.VISIBLE)
                setViewVisibility(R.id.widget_notes, if (next.isEmpty()) View.VISIBLE else View.GONE)
                if (next.isNotEmpty()) {
                    setTextViewText(R.id.widget_done, day?.optString("button"))
                    setOnClickPendingIntent(R.id.widget_done, open(context, 5, next))
                }
                setOnClickPendingIntent(R.id.widget_root, open(context, 1, "home"))
                setOnClickPendingIntent(R.id.widget_notice, open(context, 2, "notice"))
                setOnClickPendingIntent(R.id.widget_notes, open(context, 3, "notes"))
            }
        }

        @SuppressLint("DiscouragedApi") // the friend is chosen at run time, by id
        private fun friend(context: Context, id: String): Int {
            if (!Regex("[a-z]{2,20}").matches(id)) return R.mipmap.ic_launcher
            val r = context.resources.getIdentifier("lumi_$id", "drawable", context.packageName)
            return if (r != 0) r else R.mipmap.ic_launcher
        }

        private fun open(context: Context, code: Int, target: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                putExtra(EXTRA_OPEN, target)
            }
            return PendingIntent.getActivity(context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        private fun alarms(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        private fun newDay(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context, 4, Intent(context, LumiWidget::class.java).setAction(ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        /** A relaxed alarm that does not wake the phone; it only turns the page. */
        private fun atMidnight(context: Context) {
            val next = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 1)
                set(Calendar.SECOND, 0)
            }
            alarms(context).set(AlarmManager.RTC, next.timeInMillis, newDay(context))
        }
    }
}
