package com.example.iris_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat

/**
 * خدمة فورجراوند بتخلّي عملية التطبيق عايشة عشان الكشف عن كلمة التنبيه يشتغل
 * والشاشة مقفولة. الإشعار الدائم هو شرط أندرويد، مش اختيار.
 *
 * كل 30 ثانية بتكتب نبضة في SharedPreferences، وكل تشغيل جديد بيزوّد عدّاد
 * "starts"، فلو النظام قتل الخدمة وأعاد تشغيلها بنعرف من الفرق.
 */
class WakeService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private val beat = object : Runnable {
        override fun run() {
            stamp(false)
            handler.postDelayed(this, BEAT_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        ensureChannel()
        val n = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(NOTIF_ID, n)
        }
        stamp(true)
        handler.postDelayed(beat, BEAT_MS)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        stamp(false)
        return START_STICKY
    }

    /** لو المستخدم شال التطبيق من قائمة التشغيل، الخدمة تفضل عايشة. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        stamp(false)
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacks(beat)
        stamp(false)
        super.onDestroy()
    }

    private fun stamp(isStart: Boolean) {
        val sp = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val e = sp.edit().putLong(KEY_BEAT, System.currentTimeMillis())
        if (isStart) e.putInt(KEY_STARTS, sp.getInt(KEY_STARTS, 0) + 1)
        e.apply()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL) != null) return
        val ch = NotificationChannel(
            CHANNEL,
            "IRIS listening",
            NotificationManager.IMPORTANCE_LOW
        )
        ch.description = "بيبان طول ما IRIS سامع كلمة التنبيه"
        ch.setShowBadge(false)
        nm.createNotificationChannel(ch)
    }

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL)
            .setContentTitle("IRIS بيسمع")
            .setContentText("قول «هاي آيريس» أو «أوكي آيريس»")
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setOngoing(true)
            .setContentIntent(open)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    companion object {
        const val PREFS = "iris_wake"
        const val KEY_STARTS = "starts"
        const val KEY_BEAT = "beat"
        private const val CHANNEL = "iris_wake_listening"
        private const val NOTIF_ID = 4401
        private const val BEAT_MS = 60_000L

        @Volatile
        var running = false

        fun start(c: Context) {
            val i = Intent(c, WakeService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                c.startForegroundService(i)
            } else {
                c.startService(i)
            }
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, WakeService::class.java))
            running = false
        }
    }
}
