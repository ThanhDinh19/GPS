package com.friendmap.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    /**
     * Kênh "friend_events" dùng cho thông báo FCM (lời mời kết bạn, chấp nhận kết bạn).
     * Khai báo trong AndroidManifest làm kênh mặc định của Firebase Messaging.
     */
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val channel = NotificationChannel(
            "friend_events",
            "Bạn bè",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Lời mời kết bạn và thay đổi quan hệ bạn bè"
        }
        manager.createNotificationChannel(channel)
    }
}
