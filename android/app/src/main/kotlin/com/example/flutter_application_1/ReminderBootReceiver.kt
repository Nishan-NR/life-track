package com.example.flutter_application_1

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import org.json.JSONArray
import org.json.JSONObject

/**
 * Restores reminders after the phone restarts or the app is updated.
 *
 * Android fires any alarm that is set in the past at once. If the phone was off
 * for a day, the plugin would therefore show every missed reminder and nudge
 * together. This keeps only the newest reminder from the last hour, then lets
 * the plugin restore the rest. Older doses show in the app as "Not recorded".
 *
 * It reads the plugin's private storage, so recheck it when updating the plugin.
 * If the format is not as expected, nothing is removed.
 */
class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            removeStale(context)
        } catch (e: Exception) {
            Log.w("ReminderBootReceiver", "Could not remove old reminders", e)
        }
        ScheduledNotificationBootReceiver().onReceive(context, intent)
    }

    private fun removeStale(context: Context) {
        val prefs = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val saved = JSONArray(prefs.getString(STORE, null) ?: return)
        val now = Instant.now()

        val kept = mutableListOf<JSONObject>()
        val recent = mutableListOf<Pair<Instant, JSONObject>>()
        for (i in 0 until saved.length()) {
            val item = saved.getJSONObject(i)
            val time = LocalDateTime.parse(item.getString("scheduledDateTime"))
                .atZone(ZoneId.of(item.getString("timeZoneName")))
                .toInstant()
            when {
                time.isAfter(now) -> kept.add(item)
                time.isAfter(now.minus(Duration.ofHours(1))) -> recent.add(time to item)
            }
        }
        recent.maxByOrNull { it.first }?.let { kept.add(it.second) }
        // commit, because the plugin reads this again straight away.
        prefs.edit().putString(STORE, JSONArray(kept).toString()).commit()
    }

    private companion object {
        const val STORE = "scheduled_notifications"
    }
}
