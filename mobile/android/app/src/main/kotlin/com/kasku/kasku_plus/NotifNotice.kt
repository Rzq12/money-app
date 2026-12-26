package com.kasku.kasku_plus

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.Toast
import org.json.JSONObject

/** Kasku+'s own notification about a caught transaction, with the buttons Tambahkan and Tidak. */
object NotifNotice {
    private const val CHANNEL = "transactions"
    const val ADD = "com.kasku.NOTIF_ADD"
    const val SKIP = "com.kasku.NOTIF_SKIP"
    const val OPEN = "kasku.notif.open"

    private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)

    fun allowed(c: Context) = manager(c).areNotificationsEnabled()

    fun show(c: Context, item: JSONObject) {
        val words = item.optJSONObject("notice") ?: return
        val id = item.getString("id")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager(c).createNotificationChannel(NotificationChannel(CHANNEL, words.optString("channel"), NotificationManager.IMPORTANCE_HIGH))
            Notification.Builder(c, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(c).setPriority(Notification.PRIORITY_HIGH)
        }
        val open = c.packageManager.getLaunchIntentForPackage(c.packageName)?.putExtra(OPEN, true)
        builder.setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(words.optString("title"))
            .setContentText(words.optString("body"))
            .setStyle(Notification.BigTextStyle().bigText(words.optString("body")))
            .setWhen(item.optLong("time"))
            .setShowWhen(true)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_STATUS)
            // A locked screen shows that there is one, not the amount.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .addAction(button(c, ADD, id, words.optString("add")))
            .addAction(button(c, SKIP, id, words.optString("skip")))
        if (open != null) builder.setContentIntent(PendingIntent.getActivity(c, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        manager(c).notify(id, 1, builder.build())
    }

    private fun button(c: Context, action: String, id: String, label: String): Notification.Action {
        // The id is in the data so that each notification's buttons are intents of their own.
        val intent = Intent(c, NotifAnswer::class.java).setAction(action).setData(Uri.fromParts("kasku-notif", id, null))
        return Notification.Action.Builder(null, label, PendingIntent.getBroadcast(c, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
    }

    fun cancel(c: Context, id: String) = manager(c).cancel(id, 1)
}

/**
 * A press on one of the buttons. "Tidak" drops the item. "Tambahkan" marks it for the ledger, which
 * only the app itself writes: at once when it is running, else the next time it opens.
 */
class NotifAnswer : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.data?.schemeSpecificPart ?: return
        NotifNotice.cancel(context, id)
        val item = NotifStore.find(context, id) ?: return
        if (intent.action == NotifNotice.ADD) {
            NotifStore.update(context, item.put("state", "add"))
            Toast.makeText(context, item.optJSONObject("notice")?.optString("added"), Toast.LENGTH_SHORT).show()
        } else {
            NotifStore.remove(context, listOf(id))
        }
        NotifLink.changed()
    }
}
