package dev.caskade.caskade_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Posts and updates a quiet ongoing Android notification while a paired
 * Caskade instance is running a game, with quick actions for Open remote and
 * Stop.
 */
class ActiveSessionNotifier(context: Context) {
    private val appContext = context.applicationContext
    private val notificationManager =
        appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun areNotificationsEnabled(): Boolean {
        if (!notificationManager.areNotificationsEnabled()) {
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = appContext.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) {
                return false
            }
        }
        return true
    }

    fun showOrUpdate(
        gameTitle: String,
        instanceName: String,
        startedAtMillis: Long,
    ) {
        if (!areNotificationsEnabled()) {
            return
        }
        ensureChannel()

        val openRemoteIntent = Intent(appContext, MainActivity::class.java).apply {
            action = ACTION_OPEN_REMOTE
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openRemotePendingIntent = PendingIntent.getActivity(
            appContext,
            REQUEST_OPEN_REMOTE,
            openRemoteIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(appContext, ActiveSessionActionReceiver::class.java).apply {
            action = ACTION_STOP_GAME
        }
        val stopPendingIntent = PendingIntent.getBroadcast(
            appContext,
            REQUEST_STOP_GAME,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appContext, NOTIFICATION_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(appContext)
                .setPriority(Notification.PRIORITY_LOW)
                .setDefaults(0)
                .setSound(null)
                .setVibrate(null)
        }

        val whenMillis = if (startedAtMillis > 0L) startedAtMillis else System.currentTimeMillis()
        val openRemoteAction = Notification.Action.Builder(
            null as Icon?,
            "Open remote",
            openRemotePendingIntent,
        ).build()
        val stopAction = Notification.Action.Builder(
            null as Icon?,
            "Stop",
            stopPendingIntent,
        ).build()

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher_monochrome)
            .setContentTitle(gameTitle)
            .setContentText("Playing on $instanceName")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setUsesChronometer(true)
            .setShowWhen(true)
            .setWhen(whenMillis)
            .setCategory(Notification.CATEGORY_STATUS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(openRemotePendingIntent)
            .addAction(openRemoteAction)
            .addAction(stopAction)
            .build()

        try {
            notificationManager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Permission may have been revoked between the check and notify().
        }
    }

    fun clear() {
        notificationManager.cancel(NOTIFICATION_ID)
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val existing = notificationManager.getNotificationChannel(NOTIFICATION_CHANNEL_ID)
        if (existing != null) {
            return
        }
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            "Active game session",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description =
                "Shows the game currently running on your paired Caskade PC with quick controls."
            setShowBadge(false)
            enableLights(false)
            enableVibration(false)
            setSound(null, null)
        }
        notificationManager.createNotificationChannel(channel)
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/active_session"
        const val NOTIFICATION_CHANNEL_ID = "caskade_active_session"
        const val NOTIFICATION_ID = 4201
        const val ACTION_OPEN_REMOTE = "dev.caskade.app.action.OPEN_REMOTE"
        const val ACTION_STOP_GAME = "dev.caskade.app.action.STOP_GAME"

        private const val REQUEST_OPEN_REMOTE = 4202
        private const val REQUEST_STOP_GAME = 4203

        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var actionSink: ((String) -> Unit)? = null

        @Volatile
        private var pendingAction: String? = null

        fun setActionSink(sink: ((String) -> Unit)?) {
            actionSink = sink
        }

        fun recordPendingAction(action: String) {
            pendingAction = action
        }

        fun takePendingAction(): String? {
            val action = pendingAction
            pendingAction = null
            return action
        }

        fun dispatchAction(action: String) {
            if (actionSink == null) {
                pendingAction = action
                return
            }
            mainHandler.post {
                val sink = actionSink
                if (sink != null) {
                    sink.invoke(action)
                } else {
                    pendingAction = action
                }
            }
        }
    }
}
