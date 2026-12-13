package io.github.friesi23.mhabit

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver

/**
 * Re-schedules pending habit notifications when the user or carrier changes
 * the system time, date, or time zone.
 */
class HabitTimeChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_DATE_CHANGED
        ) {
            try {
                ScheduledNotificationBootReceiver().onReceive(
                    context,
                    Intent(Intent.ACTION_BOOT_COMPLETED)
                )
            } catch (_: Throwable) {
                // Best-effort reschedule; Flutter side also reconciles on resume.
            }
        }
    }
}
