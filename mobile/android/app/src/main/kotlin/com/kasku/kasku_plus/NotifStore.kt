package com.kasku.kasku_plus

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * The settings of the notification reader and the queue of what it caught. An item is
 * {id, pkg, app, title, text, time, state}; state is "raw" until Dart has read it, "new" while it
 * waits for the user, "add" once the user said yes and the ledger has not taken it yet.
 * The queue holds notification text, so it lives in the folder Android never backs up.
 */
object NotifStore {
    private const val MAX_ITEMS = 500
    private const val REPEAT_MS = 2 * 60 * 1000L

    private fun prefs(c: Context) = c.getSharedPreferences("notif_reader", Context.MODE_PRIVATE)
    private fun file(c: Context) = AtomicFile(File(c.noBackupFilesDir, "notif_inbox.json"))

    fun config(c: Context): JSONObject = try {
        JSONObject(prefs(c).getString("config", "{}")!!)
    } catch (_: JSONException) {
        JSONObject()
    }

    fun setConfig(c: Context, json: String) =
        prefs(c).edit().putString("config", json).putLong("since", System.currentTimeMillis()).apply()

    /** When the user last changed the settings. What was on screen before that was never asked for. */
    fun since(c: Context) = prefs(c).getLong("since", 0)

    /** Android's question about showing notifications was put to the user before. */
    fun asked(c: Context) = prefs(c).getBoolean("asked", false)

    fun setAsked(c: Context) = prefs(c).edit().putBoolean("asked", true).apply()

    @Synchronized
    fun items(c: Context): List<JSONObject> = try {
        val a = JSONArray(String(file(c).readFully(), Charsets.UTF_8))
        List(a.length()) { a.getJSONObject(it) }
    } catch (_: IOException) {
        emptyList()
    } catch (_: JSONException) {
        emptyList()
    }

    private fun save(c: Context, items: List<JSONObject>) {
        val f = file(c)
        val out = f.startWrite()
        try {
            out.write(JSONArray(items).toString().toByteArray(Charsets.UTF_8))
            f.finishWrite(out)
        } catch (e: IOException) {
            f.failWrite(out)
            throw e
        }
    }

    fun find(c: Context, id: String) = items(c).firstOrNull { it.optString("id") == id }

    /** Queues a caught notification, unless the same text of the same app was just caught. */
    @Synchronized
    fun add(c: Context, pkg: String, app: String, title: String, text: String, time: Long, key: String, posted: Long): Boolean {
        if (repeated(c, "$pkg\n$title\n$text".hashCode(), time, key, posted)) return false
        val item = JSONObject()
            .put("id", UUID.randomUUID().toString()).put("pkg", pkg).put("app", app)
            .put("title", title).put("text", text).put("time", time).put("state", "raw")
        save(c, (items(c) + item).takeLast(MAX_ITEMS))
        return true
    }

    // Apps post one notification again to update it (same key and own time), and some post it twice
    // in a row. A second equal payment later on has another time and is kept.
    private fun repeated(c: Context, hash: Int, time: Long, key: String, posted: Long): Boolean {
        val old = try {
            JSONArray(prefs(c).getString("seen", "[]")!!)
        } catch (_: JSONException) {
            JSONArray()
        }
        val seen = List(old.length()) { old.getJSONObject(it) }
        if (seen.any {
                it.optInt("h") == hash && (time - it.optLong("t") in 0 until REPEAT_MS || (posted != 0L && it.optLong("w") == posted && it.optString("k") == key))
            }
        ) return true
        val next = seen.takeLast(49) + JSONObject().put("h", hash).put("t", time).put("w", posted).put("k", key)
        prefs(c).edit().putString("seen", JSONArray(next).toString()).apply()
        return false
    }

    /** Puts [item] in the place of the one with its id. */
    @Synchronized
    fun update(c: Context, item: JSONObject) = save(c, items(c).map { if (it.optString("id") == item.optString("id")) item else it })

    @Synchronized
    fun remove(c: Context, ids: Collection<String>) = save(c, items(c).filter { it.optString("id") !in ids })

    @Synchronized
    fun clear(c: Context) {
        file(c).delete()
        prefs(c).edit().remove("config").remove("since").remove("seen").apply()
    }
}
