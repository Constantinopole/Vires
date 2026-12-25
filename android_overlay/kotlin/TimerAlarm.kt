package __NS__

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.provider.Settings

/** Rings when a timer ends while Vires is in the background or the phone is locked. */
class TimerAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val custom = customSound(context)
        val sound = custom ?: Settings.System.DEFAULT_ALARM_ALERT_URI
        val audio = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            // Android never changes the sound of an existing channel, so each sound has its own
            val id = if (custom != null) "timer_own_sound" else "timer_alarm_sound"
            val channel = NotificationChannel(id, "Timers", NotificationManager.IMPORTANCE_HIGH)
            channel.setSound(sound, audio)
            channel.enableVibration(true)
            channel.vibrationPattern = BUZZ
            channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            manager.createNotificationChannel(channel)
            Notification.Builder(context, id).setTimeoutAfter(20_000) // never ring for too long
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setSound(sound, audio)
                .setVibrate(BUZZ)
                .setPriority(Notification.PRIORITY_MAX)
        }
        manager.notify(
            NOTE,
            builder
                .setSmallIcon(R.drawable.ic_stat_timer)
                .setContentTitle("Vires")
                .setContentText(intent.getStringExtra("text") ?: "Time's up")
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setContentIntent(openApp(context))
                .setAutoCancel(true)
                .build())
    }

    companion object {
        private const val NOTE = 1
        private const val MAX = 120 // alarms at once: enough for 60 rounds of work and rest
        private val BUZZ = longArrayOf(0, 400, 200, 400, 200, 600)

        fun set(context: Context, times: List<Long>, texts: List<String>) {
            clear(context)
            val alarms = context.getSystemService(AlarmManager::class.java)
            val exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
            for (i in 0 until minOf(times.size, texts.size, MAX)) {
                val intent = Intent(context, TimerAlarm::class.java).putExtra("text", texts[i])
                val ring = PendingIntent.getBroadcast(
                    context, i, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                if (exact) {
                    alarms.setAlarmClock(AlarmManager.AlarmClockInfo(times[i], openApp(context)), ring)
                } else {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, times[i], ring)
                }
            }
        }

        /** Cancels waiting alarms and stops one that is ringing. */
        fun clear(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, TimerAlarm::class.java)
            for (i in 0 until MAX) {
                val old = PendingIntent.getBroadcast(
                    context, i, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE) ?: continue
                alarms.cancel(old)
                old.cancel()
            }
            context.getSystemService(NotificationManager::class.java).cancel(NOTE)
        }

        private fun openApp(context: Context): PendingIntent? {
            val intent = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
            return PendingIntent.getActivity(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        /** Your own timer.mp3, if the app was built with one. */
        private fun customSound(context: Context): Uri? {
            val id = context.resources.getIdentifier("timer_sound", "raw", context.packageName)
            return if (id == 0) null else Uri.parse("android.resource://${context.packageName}/$id")
        }
    }
}
