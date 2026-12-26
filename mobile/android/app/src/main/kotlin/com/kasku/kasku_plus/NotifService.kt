package com.kasku.kasku_plus

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * Android's notification listener. It looks only at the apps the user linked to an account, and only
 * at texts with an amount in rupiah; everything else is left alone and never stored.
 */
class NotifService : NotificationListenerService() {
    /**
     * Android disconnects the listener when the app is updated or killed, and sends nothing posted
     * until it connects again. Those still on screen are caught here; the store skips the known ones.
     */
    override fun onListenerConnected() {
        val since = NotifStore.since(this)
        val missed = try {
            activeNotifications.orEmpty().filter { it.postTime >= since }.sortedBy { it.postTime }
        } catch (e: RuntimeException) {
            Log.w("NotifService", "Could not read the notifications on screen", e)
            emptyList()
        }
        missed.forEach { queue(it) }
        NotifParser.run(this)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (queue(sbn)) NotifParser.run(this)
    }

    private fun queue(sbn: StatusBarNotification): Boolean {
        val config = NotifStore.config(this)
        if (!config.optBoolean("enabled")) return false
        val app = config.optJSONObject("apps")?.optJSONObject(sbn.packageName) ?: return false
        val n = sbn.notification
        if (n.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_ONGOING_EVENT) != 0) return false
        val x = n.extras
        val title = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (x.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: x.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (!RUPIAH.containsMatchIn("$title $text")) return false
        return NotifStore.add(this, sbn.packageName, app.optString("name"), title, text, sbn.postTime, sbn.key, n.`when`)
    }

    private companion object {
        val RUPIAH = Regex("(rp|idr)[.\\s\\u00a0]*\\d", RegexOption.IGNORE_CASE)
    }
}
