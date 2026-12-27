package org.maatram.maatram_volunteer_quest

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var navChannel: MethodChannel? = null
    private var pendingLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingLink = intent?.getStringExtra("link")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "maatram_announcements",
                "Volunteering Announcements",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Tier-targeted volunteering opportunity announcements"
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        navChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.maatram/push_nav"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeInitialLink" -> {
                        val link = pendingLink
                        pendingLink = null
                        result.success(link)
                    }
                    "clearNotifications" -> {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        manager.cancelAll()
                        getSharedPreferences("maatram_fcm_versions", Context.MODE_PRIVATE)
                            .edit()
                            .clear()
                            .apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = intent.getStringExtra("link")
        if (!link.isNullOrEmpty()) {
            if (navChannel != null) {
                navChannel?.invokeMethod("onLink", link)
            } else {
                pendingLink = link
            }
        }
    }
}
