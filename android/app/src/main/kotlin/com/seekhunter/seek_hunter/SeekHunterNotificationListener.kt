package com.seekhunter.seek_hunter

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.content.Context

/**
 * NotificationListenerService — নোটিফিকেশন পড়া ও উত্তর দেওয়া (§6.2)।
 * অনুমতি: ফোন সেটিংস → Notification access → Seek Hunter।
 */
class SeekHunterNotificationListener : NotificationListenerService() {
    companion object {
        @Volatile var instance: SeekHunterNotificationListener? = null
            private set

        private const val MAX_NOTIFICATIONS = 50
    }

    override fun onListenerConnected() {
        instance = this
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    fun readNotifications(): List<Map<String, Any?>> {
        val me = instance ?: return emptyList()
        return me.activeNotifications.take(MAX_NOTIFICATIONS).mapNotNull { sbn ->
            notificationToMap(sbn)
        }
    }

    private fun notificationToMap(sbn: StatusBarNotification): Map<String, Any?>? {
        val extras = sbn.notification?.extras ?: return null
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        return mapOf(
            "package" to sbn.packageName,
            "id" to sbn.id,
            "key" to sbn.key,
            "title" to title,
            "text" to text,
            "postedAt" to sbn.postTime,
        )
    }

    /// Notification.actions-এ reply RemoteInput থাকলে উত্তর দেওয়া যায়।
    fun reply(key: String, message: String): Boolean {
        val me = instance ?: return false
        val sbn = me.activeNotifications.firstOrNull { it.key == key } ?: return false
        val actions = sbn.notification.actions ?: return false
        val replyAction = actions.firstOrNull { action ->
            action.remoteInputs != null && action.remoteInputs.isNotEmpty()
        } ?: return false

        val remoteInput = replyAction.remoteInputs.first()
        val intent = android.content.Intent()
        val bundle = android.os.Bundle()
        bundle.putCharSequence(remoteInput.resultKey, message)
        android.app.RemoteInput.addResultsToIntent(remoteInput.remoteInputs, intent, bundle)
        return try {
            replyAction.actionIntent.send(this, 0, intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}

/// Dart-এ context লাগলে।
val Context.notificationListener: SeekHunterNotificationListener?
    get() = SeekHunterNotificationListener.instance
