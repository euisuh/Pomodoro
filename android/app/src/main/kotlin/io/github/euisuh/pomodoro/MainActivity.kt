package io.github.euisuh.pomodoro

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val CHANNEL = "pomodoro_completion"
private const val ALERT_ID = 1
private var activityResumed = false
private const val ACTIVE_SESSION = "active"
private const val DELIVERED_SESSION = "delivered"
private const val SESSION_ID = "sessionId"

private fun Context.completionState() =
    getSharedPreferences("completion", Context.MODE_PRIVATE)

class MainActivity : FlutterActivity() {
    private var requestedNotifications = false

    override fun onResume() {
        super.onResume()
        activityResumed = true
    }

    override fun onPause() {
        activityResumed = false
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pomodoro/completion")
            .setMethodCallHandler { call, result ->
                val alarm = getSystemService(AlarmManager::class.java)
                val state = completionState()
                when (call.method) {
                    "clock" -> result.success(SystemClock.elapsedRealtime())
                    "play" -> {
                        if (!CompletionPolicy.shouldPlay(
                                call.arguments as? String, state.getString(DELIVERED_SESSION, null)
                            )
                        ) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 80)
                            try {
                                result.success(tone.startTone(ToneGenerator.TONE_PROP_BEEP, 250))
                            } finally {
                                Handler(Looper.getMainLooper()).postDelayed({ tone.release() }, 250L)
                            }
                        } catch (error: RuntimeException) {
                            result.error("play-failed", error.message, null)
                        }
                    }
                    "cancel" -> {
                        alarm.cancel(completionIntent())
                        state.edit().remove(ACTIVE_SESSION).apply()
                        if (call.arguments != true) {
                            getSystemService(NotificationManager::class.java).cancel(ALERT_ID)
                        }
                        result.success(null)
                    }
                    "schedule" -> {
                        val session = call.argument<String>(SESSION_ID)
                        if (session == null) {
                            result.error("invalid-alert", "Missing session ID", null)
                            return@setMethodCallHandler
                        }
                        if (!CompletionPolicy.shouldPlay(
                                session, state.getString(DELIVERED_SESSION, null)
                            )
                        ) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        state.edit().putString(ACTIVE_SESSION, session).apply()
                        val delay = call.argument<Number>("delayMs")!!.toLong().coerceAtLeast(0)
                        val trigger = SystemClock.elapsedRealtime() + delay
                        val intent = completionIntent(call.argument<String>("body"), session)
                        try {
                            if (CompletionPolicy.useExactAlarm(
                                    Build.VERSION.SDK_INT,
                                    Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()
                                )
                            ) {
                                alarm.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
                            } else {
                                alarm.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
                            }
                        } catch (_: SecurityException) {
                            alarm.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, intent)
                        }
                        if (Build.VERSION.SDK_INT >= 33 && !requestedNotifications &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED
                        ) {
                            requestedNotifications = true
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun completionIntent(body: String? = null, session: String? = null): PendingIntent =
        PendingIntent.getBroadcast(
            this, ALERT_ID,
            Intent(this, CompletionReceiver::class.java)
                .putExtra("body", body)
                .putExtra(SESSION_ID, session),
            PendingIntent.FLAG_IMMUTABLE or
                (if (session == null) 0 else PendingIntent.FLAG_UPDATE_CURRENT)
        )
}

class CompletionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val session = intent.getStringExtra(SESSION_ID) ?: return
        val state = context.completionState()
        val manager = context.getSystemService(NotificationManager::class.java)
        val permitted = Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        if (!CompletionPolicy.shouldPost(
                session, state.getString(ACTIVE_SESSION, null),
                state.getString(DELIVERED_SESSION, null), activityResumed,
                permitted && (Build.VERSION.SDK_INT < 24 || manager.areNotificationsEnabled())
            )
        ) return

        val notification = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Timer completion", NotificationManager.IMPORTANCE_HIGH)
            )
            if (manager.getNotificationChannel(CHANNEL).importance ==
                NotificationManager.IMPORTANCE_NONE
            ) return
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        }
        val openApp = PendingIntent.getActivity(
            context, ALERT_ID, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE
        )
        manager.notify(
            ALERT_ID,
            notification.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Pomodoro interval complete")
                .setContentText(intent.getStringExtra("body"))
                .setContentIntent(openApp)
                .setAutoCancel(true)
                .build()
        )
        // The receiver can exit before Dart restores the expired session.
        state.edit().putString(DELIVERED_SESSION, session).commit()
    }
}
