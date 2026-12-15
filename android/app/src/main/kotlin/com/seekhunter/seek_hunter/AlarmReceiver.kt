package com.seekhunter.seek_hunter

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** M7: alarm_set টুলের জন্য ছোট রিসিভার — অ্যালার্ম বাজলে নোটিফিকেশন দেয়। */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val label = intent.getStringExtra("label") ?: "Seek Hunter"
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "seek_alarms"
        nm.createNotificationChannel(
            NotificationChannel(channelId, "Alarms", NotificationManager.IMPORTANCE_HIGH)
        )
        val tap = PendingIntent.getActivity(
            context, 0,
            context.packageManager.getLaunchIntentForPackage(context.packageName),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notif = android.app.Notification.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Seek Hunter")
            .setContentText(label)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        nm.notify(2001, notif)
    }
}
