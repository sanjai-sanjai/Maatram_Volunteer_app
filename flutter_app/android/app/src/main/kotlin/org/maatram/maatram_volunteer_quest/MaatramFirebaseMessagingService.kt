package org.maatram.maatram_volunteer_quest

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

class MaatramFirebaseMessagingService : FlutterFirebaseMessagingService() {

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)
        val data = remoteMessage.data
        val eventId = data["event_id"]?.trim().orEmpty()
        if (eventId.isEmpty()) return

        val countVersion = data["count_version"]?.toLongOrNull() ?: 0L
        if (countVersion > 0L && !shouldApplyVersion(eventId, countVersion)) {
            return
        }

        val eventName = data["event_name"]?.trim().takeIf { !it.isNullOrEmpty() }
            ?: remoteMessage.notification?.title
            ?: "Maatram Volunteering"
        val confirmed = data["confirmed_count"]?.toIntOrNull()
        val capacity = data["capacity"]?.toIntOrNull()
        val cancelled = data["cancelled"] == "true"
        val isFull = capacity != null && capacity > 0 && confirmed != null && confirmed >= capacity
        val date = data["date"]?.trim().orEmpty()
        val location = data["location"]?.trim().orEmpty()
        val description = when {
            cancelled -> "This event has been cancelled."
            isFull -> "The event is now full."
            !data["description"].isNullOrBlank() -> data["description"]!!.trim()
            !remoteMessage.notification?.body.isNullOrBlank() -> remoteMessage.notification!!.body!!
            else -> "Click to view more about it."
        }
        val countText = if (confirmed != null && capacity != null && capacity > 0) {
            if (isFull) "$confirmed/$capacity\nFull" else "$confirmed/$capacity"
        } else {
            ""
        }

        val detailsIntent = buildLaunchIntent("/opportunities/$eventId", eventId.hashCode() * 31 + 1)
        val registerIntent = buildLaunchIntent("/opportunities/$eventId", eventId.hashCode() * 31 + 2)
        val notificationId = eventId.hashCode()

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        try {
            val collapsed = RemoteViews(packageName, R.layout.notification_event_sync_collapsed).apply {
                setTextViewText(R.id.notif_heading, if (cancelled) "Event Cancelled" else "New Opportunity")
                setTextViewText(R.id.notif_title, eventName)
                setTextViewText(R.id.notif_count_badge, countText.replace("\n", " "))
                setInt(
                    R.id.notif_count_badge,
                    "setBackgroundResource",
                    if (isFull || cancelled) R.drawable.bg_notif_badge_red else R.drawable.bg_notif_badge_yellow
                )
                setTextColor(
                    R.id.notif_count_badge,
                    if (isFull || cancelled) Color.parseColor("#B91C1C") else Color.parseColor("#08090D")
                )
            }

            val expanded = RemoteViews(packageName, R.layout.notification_event_sync_expanded).apply {
                setTextViewText(R.id.notif_heading, if (cancelled) "Event Cancelled" else "New Opportunity")
                setTextViewText(R.id.notif_title, eventName)
                setTextViewText(R.id.notif_desc, description)
                setTextViewText(R.id.notif_date, date.ifEmpty { "Upcoming" })
                setTextViewText(R.id.notif_location, location.ifEmpty { "Maatram" })
                setTextViewText(R.id.notif_count_badge, countText)
                setInt(
                    R.id.notif_count_badge,
                    "setBackgroundResource",
                    if (isFull || cancelled) R.drawable.bg_notif_badge_red else R.drawable.bg_notif_badge_yellow
                )
                setTextColor(
                    R.id.notif_count_badge,
                    if (isFull || cancelled) Color.parseColor("#B91C1C") else Color.parseColor("#08090D")
                )
                setTextViewText(
                    R.id.notif_btn_register,
                    if (cancelled) "Cancelled" else if (isFull) "Full" else "Register Now"
                )
                setOnClickPendingIntent(R.id.notif_btn_details, detailsIntent)
                setOnClickPendingIntent(R.id.notif_btn_register, registerIntent)
            }

            val notification = NotificationCompat.Builder(this, "maatram_announcements")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(eventName)
                .setContentText(description)
                .setStyle(NotificationCompat.DecoratedCustomViewStyle())
                .setCustomContentView(collapsed)
                .setCustomBigContentView(expanded)
                .setContentIntent(detailsIntent)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()

            manager.notify(notificationId, notification)
        } catch (_: Throwable) {
            // Standard notification fallback when OEM restricts custom RemoteViews
            val fallbackBody = if (countText.isNotEmpty()) {
                "$description (${countText.replace("\n", " ")})"
            } else {
                description
            }
            val fallback = NotificationCompat.Builder(this, "maatram_announcements")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(eventName)
                .setContentText(fallbackBody)
                .setStyle(NotificationCompat.BigTextStyle().bigText(fallbackBody))
                .setContentIntent(detailsIntent)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()
            manager.notify(notificationId, fallback)
        }
    }

    private fun shouldApplyVersion(eventId: String, version: Long): Boolean {
        val prefs = getSharedPreferences("maatram_fcm_versions", Context.MODE_PRIVATE)
        val key = "ver_$eventId"
        val prev = prefs.getLong(key, 0L)
        if (version <= prev) return false
        prefs.edit().putLong(key, version).apply()
        return true
    }

    private fun buildLaunchIntent(route: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("link", route)
        }
        return PendingIntent.getActivity(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
