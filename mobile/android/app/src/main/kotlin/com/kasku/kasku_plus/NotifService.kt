package com.kasku.kasku_plus

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Android's notification listener. It looks only at the apps the user linked to an account, and only
 * at texts with an amount in rupiah; everything else is left alone and never stored.
 */
class NotifService : NotificationListenerService() {
    override fun onListenerConnected() = NotifParser.run(this)

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val config = NotifStore.config(this)
        if (!config.optBoolean("enabled")) return
        val app = config.optJSONObject("apps")?.optJSONObject(sbn.packageName) ?: return
        val n = sbn.notification
        if (n.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_ONGOING_EVENT) != 0) return
        val x = n.extras
        val title = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (x.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: x.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (!RUPIAH.containsMatchIn("$title $text")) return
        if (NotifStore.add(this, sbn.packageName, app.optString("name"), title, text, sbn.postTime, sbn.key, n.`when`)) NotifParser.run(this)
    }

    private companion object {
        val RUPIAH = Regex("(rp|idr)[.\\s\\u00a0]*\\d", RegexOption.IGNORE_CASE)
    }
}
