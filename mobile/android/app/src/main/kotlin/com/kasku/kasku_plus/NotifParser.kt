package com.kasku.kasku_plus

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Reads the raw items of the queue with the Dart parser (notifMain in lib/main.dart), in an engine
 * without a screen that lives only while there is something to read. It works with the app closed.
 * Everything here runs on the main thread.
 */
object NotifParser {
    private const val TIMEOUT_MS = 30_000L
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null

    fun run(context: Context) {
        val c = context.applicationContext
        // A running engine asks for more until nothing is left.
        if (engine != null || raw(c).isEmpty()) return
        // No plugins: they expect an activity, and the parser needs none.
        val e = FlutterEngine(c, null, false)
        engine = e
        MethodChannel(e.dartExecutor.binaryMessenger, "kasku/notif-parse").setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    val items = raw(c)
                    if (items.isEmpty()) stop(e)
                    result.success(
                        if (items.isEmpty()) null
                        else mapOf(
                            "dir" to File(c.filesDir, "kasku").path,
                            "config" to NotifStore.config(c).toString(),
                            "items" to JSONArray(items).toString(),
                        ),
                    )
                }
                "parsed" -> {
                    val ids = call.argument<List<String>>("ids").orEmpty()
                    val found = JSONArray(call.argument<String>("items") ?: "[]")
                    val items = List(found.length()) { found.getJSONObject(it) }
                    NotifStore.remove(c, ids - items.map { it.optString("id") }.toSet())
                    for (item in items) {
                        NotifStore.update(c, item)
                        NotifNotice.show(c, item)
                    }
                    NotifLink.changed()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(FlutterInjector.instance().flutterLoader().findAppBundlePath(), "notifMain"))
        // Items it did not get to stay raw and are read at the next notification or app start.
        main.postDelayed({
            if (engine === e) {
                Log.w("NotifParser", "The parser did not finish in time")
                stop(e)
            }
        }, TIMEOUT_MS)
    }

    private fun raw(c: Context): List<JSONObject> = NotifStore.items(c).filter { it.optString("state") == "raw" }

    // Free for the next notification at once; the engine itself goes after its last answer is sent.
    private fun stop(e: FlutterEngine) {
        engine = null
        main.post { e.destroy() }
    }
}
