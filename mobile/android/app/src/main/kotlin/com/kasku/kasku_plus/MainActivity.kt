package com.kasku.kasku_plus

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import kotlin.concurrent.thread

/** The running app's side of the notification reader; null while no screen is alive. */
object NotifLink {
    var channel: MethodChannel? = null

    fun changed() {
        channel?.invokeMethod("changed", null)
    }
}

class MainActivity : FlutterActivity() {
    /** The app was opened by a tap on one of its transaction notifications. */
    private var opened = false

    override fun onCreate(savedInstanceState: Bundle?) {
        val again = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        opened = savedInstanceState == null && !again && intent.getBooleanExtra(NotifNotice.OPEN, false)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(NotifNotice.OPEN, false)) {
            opened = true
            NotifLink.channel?.invokeMethod("open", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NotifLink.channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasku/notif").apply { setMethodCallHandler(::onCall) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        NotifLink.channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> return result.success(
                mapOf(
                    "access" to hasAccess(),
                    "canNotify" to NotifNotice.allowed(this),
                    "config" to NotifStore.config(this).toString(),
                    "items" to JSONArray(NotifStore.items(this)).toString(),
                ),
            )
            "opened" -> {
                result.success(opened)
                opened = false
                return
            }
            // Reading a hundred app names takes a while: off the main thread.
            "apps" -> {
                thread {
                    val apps = launchableApps()
                    runOnUiThread { result.success(apps) }
                }
                return
            }
            "setConfig" -> NotifStore.setConfig(this, call.arguments as String)
            "remove" -> {
                val ids = (call.arguments as List<*>).map { it as String }
                NotifStore.remove(this, ids)
                ids.forEach { NotifNotice.cancel(this, it) }
            }
            "clear" -> {
                NotifStore.items(this).forEach { NotifNotice.cancel(this, it.optString("id")) }
                NotifStore.clear(this)
            }
            "parse" -> NotifParser.run(this)
            "openAccess" -> openAccess()
            "openAppInfo" -> startActivity(appInfo())
            "askNotify" -> askNotify()
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun appInfo() = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))

    private fun hasAccess(): Boolean {
        val on = Settings.Secure.getString(contentResolver, "enabled_notification_listeners").orEmpty()
        return on.split(":").any { ComponentName.unflattenFromString(it) == ComponentName(this, NotifService::class.java) }
    }

    /** The apps with an icon in the launcher, by name, without this one. */
    private fun launchableApps(): List<Map<String, String>> {
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.applicationInfo }
            .filter { it.packageName != packageName }
            .distinctBy { it.packageName }
            .map { mapOf("pkg" to it.packageName, "name" to it.loadLabel(packageManager).toString()) }
            .sortedBy { it.getValue("name").lowercase() }
    }

    private fun openAccess() {
        val all = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return startActivity(all)
        val own = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
            .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, ComponentName(this, NotifService::class.java).flattenToString())
        // Not every maker ships the page of a single app.
        try {
            startActivity(own)
        } catch (_: android.content.ActivityNotFoundException) {
            startActivity(all)
        }
    }

    private fun askNotify() {
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED &&
            (!NotifStore.asked(this) || shouldShowRequestPermissionRationale(permission))
        ) {
            NotifStore.setAsked(this)
            return requestPermissions(arrayOf(permission), 71)
        }
        // Refused for good, or switched off in the settings: only the settings can turn it on again.
        startActivity(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            else appInfo(),
        )
    }
}
