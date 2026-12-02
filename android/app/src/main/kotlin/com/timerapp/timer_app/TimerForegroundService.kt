package com.timerapp.timer_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.VolumeProvider
import android.media.session.MediaSession
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class TimerForegroundService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var wakeLock: PowerManager.WakeLock? = null
    private var ticking = false
    private var pulsing = false
    private var pulses = 0
    private var lastDisplaySec = -1L
    private var nextPulseElapsed = 0L
    private var player: MediaPlayer? = null
    private var playingUri: String = ""
    private var session: MediaSession? = null
    private var screenRegistered = false

    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                HardwareActions.perform(context, "power")
            }
        }
    }

    private val tick = object : Runnable {
        override fun run() {
            if (!ticking) return
            if (TimerStore.phase == Phase.RUNNING) {
                val remaining = TimerStore.remainingMs()
                if (remaining <= 0L) {
                    ticking = false
                    TimerEngine.finish(this@TimerForegroundService)
                    return
                }
                publish(remaining)
                return
            }
            if (TimerStore.restPhase == RestPhase.RUNNING) {
                val remaining = TimerStore.restRemainingMs()
                if (remaining <= 0L) {
                    ticking = false
                    TimerEngine.finishRest(this@TimerForegroundService)
                    return
                }
                publish(remaining)
                return
            }
            ticking = false
        }
    }

    private fun publish(remaining: Long) {
        val displaySec = (remaining + 999) / 1000
        if (displaySec != lastDisplaySec) {
            lastDisplaySec = displaySec
            notificationManager().notify(NOTIFICATION_ID, buildNotification())
        }
        TimerBridge.emit()
        handler.postDelayed(tick, TICK_MS)
    }

    private val pulse = object : Runnable {
        override fun run() {
            if (!pulsing || !TimerStore.isAlerting()) {
                pulsing = false
                return
            }
            vibrateOnce()
            pulses += 1
            if (pulses == 1 || pulses % 600 == 0) {
                refreshWake(ALERT_WAKE_MS)
            }
            nextPulseElapsed += PULSE_PERIOD_MS
            val now = SystemClock.elapsedRealtime()
            if (nextPulseElapsed <= now) nextPulseElapsed = now + PULSE_PERIOD_MS
            handler.postDelayed(this, nextPulseElapsed - now)
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        ensureChannels()
        TimerStore.ensureLoaded(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        TimerStore.ensureLoaded(this)
        ensureChannels()
        try {
            goForeground(buildNotification())
        } catch (_: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        when (intent?.action) {
            ACTION_PAUSE -> TimerEngine.pause(this)
            ACTION_RESUME -> TimerEngine.resume(this)
            ACTION_STOP -> TimerEngine.stop(this)
            ACTION_RESTART, ACTION_REPEAT -> TimerEngine.restart(this)
            ACTION_DISMISS -> TimerEngine.dismiss(this)
            ACTION_RESET -> TimerEngine.reset(this)
            ACTION_REST_RESTART -> TimerEngine.restartRest(this)
            ACTION_REST_STOP -> TimerEngine.stopRest(this)
            else -> applySideEffects()
        }
        return if (TimerStore.needsService()) START_STICKY else START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        TimerStore.ensureLoaded(this)
        val now = SystemClock.elapsedRealtime()
        when {
            TimerStore.phase == Phase.RUNNING && TimerStore.endElapsed > now ->
                AlarmScheduler.schedule(this, TimerStore.endElapsed)
            TimerStore.restPhase == RestPhase.RUNNING && TimerStore.restEndElapsed > now ->
                AlarmScheduler.schedule(this, TimerStore.restEndElapsed)
        }
        if (TimerStore.needsService()) {
            try {
                goForeground(buildNotification())
            } catch (_: RuntimeException) {
                // The exact alarm still wakes the process at the end timestamp.
            }
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        ticking = false
        pulsing = false
        stopAudio()
        releaseHardwareKeys()
        releaseWake()
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    fun applySideEffects() {
        val now = SystemClock.elapsedRealtime()
        when {
            TimerStore.phase == Phase.RUNNING -> {
                stopAlert()
                releaseWake()
                if (TimerStore.endElapsed > now) {
                    AlarmScheduler.schedule(this, TimerStore.endElapsed)
                }
                beginTicking()
                goForeground(buildNotification())
            }
            TimerStore.phase == Phase.PAUSED -> {
                stopAlert()
                ticking = false
                handler.removeCallbacks(tick)
                releaseWake()
                goForeground(buildNotification())
            }
            TimerStore.restPhase == RestPhase.RUNNING -> {
                stopAlert()
                releaseWake()
                if (TimerStore.restEndElapsed > now) {
                    AlarmScheduler.schedule(this, TimerStore.restEndElapsed)
                }
                beginTicking()
                goForeground(buildNotification())
            }
            TimerStore.isAlerting() -> {
                ticking = false
                handler.removeCallbacks(tick)
                startAlert(TimerStore.alertSlot())
                goForeground(buildNotification())
            }
            else -> shutdown()
        }
    }

    private fun beginTicking() {
        ticking = true
        lastDisplaySec = -1L
        handler.removeCallbacks(tick)
        handler.post(tick)
    }

    private fun startAlert(slot: String) {
        holdHardwareKeys()
        if (TimerStore.muted) {
            stopVibration()
            stopAudio()
            return
        }
        startVibrationLoop()
        if (!TimerStore.audioEnabled) {
            stopAudio()
            return
        }
        val uri = TimerStore.audioFor(slot)
        if (uri.isEmpty()) {
            stopAudio()
            return
        }
        val playing = try {
            player?.isPlaying == true
        } catch (_: Exception) {
            false
        }
        if (playingUri == uri && (playing || player != null)) return
        startAudio(uri)
    }

    private fun startAudio(uri: String) {
        stopAudio()
        val created = MediaPlayer()
        player = created
        playingUri = uri
        try {
            created.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            created.setDataSource(this, Uri.parse(uri))
            created.isLooping = true
            created.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            created.setOnPreparedListener { ready ->
                if (player === ready &&
                    TimerStore.audioEnabled &&
                    TimerStore.isAlerting() &&
                    !TimerStore.muted
                ) {
                    ready.start()
                }
            }
            created.setOnErrorListener { _, _, _ ->
                stopAudio()
                true
            }
            created.prepareAsync()
        } catch (_: Exception) {
            stopAudio()
        }
    }

    private fun stopAudio() {
        playingUri = ""
        val current = player ?: return
        player = null
        try {
            current.reset()
        } catch (_: Exception) {
        }
        current.release()
    }

    private fun stopAlert() {
        stopVibration()
        stopAudio()
        releaseHardwareKeys()
    }

    private fun holdHardwareKeys() {
        if (!screenRegistered) {
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(screenOff, filter, RECEIVER_EXPORTED)
            } else {
                registerReceiver(screenOff, filter)
            }
            screenRegistered = true
        }
        if (session != null) return
        val created = MediaSession(this, "my_timer")
        created.setPlaybackToRemote(object : VolumeProvider(VolumeProvider.VOLUME_CONTROL_ABSOLUTE, 2, 1) {
            override fun onAdjustVolume(direction: Int) {
                when (direction) {
                    1 -> HardwareActions.perform(this@TimerForegroundService, "volumeUp")
                    -1 -> HardwareActions.perform(this@TimerForegroundService, "volumeDown")
                }
            }
        })
        created.isActive = true
        session = created
    }

    private fun releaseHardwareKeys() {
        if (screenRegistered) {
            try {
                unregisterReceiver(screenOff)
            } catch (_: Exception) {
            }
            screenRegistered = false
        }
        session?.let { current ->
            current.isActive = false
            current.release()
        }
        session = null
    }

    private fun startVibrationLoop() {
        if (pulsing) return
        pulsing = true
        pulses = 0
        refreshWake(ALERT_WAKE_MS)
        nextPulseElapsed = SystemClock.elapsedRealtime()
        handler.removeCallbacks(pulse)
        handler.post(pulse)
    }

    private fun stopVibration() {
        pulsing = false
        handler.removeCallbacks(pulse)
        vibrator()?.cancel()
    }

    private fun vibrateOnce() {
        val vibrator = vibrator() ?: return
        if (!vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val effect = VibrationEffect.createOneShot(VIBRATE_MS, VibrationEffect.DEFAULT_AMPLITUDE)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val attrs = android.os.VibrationAttributes.createForUsage(
                    android.os.VibrationAttributes.USAGE_ALARM,
                )
                vibrator.vibrate(effect, attrs)
            } else {
                vibrator.vibrate(effect)
            }
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(VIBRATE_MS)
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            getSystemService(VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun refreshWake(timeoutMs: Long) {
        releaseWake()
        val powerManager = getSystemService(POWER_SERVICE) as PowerManager
        val lock = wakeLock ?: powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "timerapp:countdown",
        ).also {
            it.setReferenceCounted(false)
            wakeLock = it
        }
        lock.acquire(timeoutMs.coerceIn(60_000L, 24 * 60 * 60 * 1000L))
    }

    private fun releaseWake() {
        val lock = wakeLock ?: return
        if (lock.isHeld) lock.release()
    }

    private fun shutdown() {
        ticking = false
        stopAlert()
        releaseWake()
        AlarmScheduler.cancel(this)
        handler.removeCallbacksAndMessages(null)
        removeForeground()
        stopSelf()
    }

    private fun removeForeground() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun goForeground(notification: Notification) {
        if (Build.VERSION.SDK_INT >= 34) {
            val special = ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            val exempt = ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED
            val media = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            try {
                startForeground(NOTIFICATION_ID, notification, special or exempt or media)
            } catch (_: RuntimeException) {
                startForeground(NOTIFICATION_ID, notification, special)
            }
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = notificationManager()
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Timer",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Silent countdown"
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val restActive = TimerStore.restPhase == RestPhase.RUNNING ||
            (TimerStore.restPhase == RestPhase.FINISHED && TimerStore.restAlertActive)
        val time = TimerStore.format(
            if (restActive) TimerStore.restRemainingMs() else TimerStore.remainingMs(),
        )
        val text = when {
            TimerStore.restPhase == RestPhase.RUNNING -> "Secondary · $time"
            TimerStore.restPhase == RestPhase.FINISHED && TimerStore.restAlertActive ->
                "Secondary is up"
            TimerStore.phase == Phase.RUNNING -> "$time remaining"
            TimerStore.phase == Phase.PAUSED -> "Paused · $time"
            TimerStore.phase == Phase.FINISHED -> "Time's up"
            else -> "my_timer"
        }
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_timer)
            .setContentTitle("my_timer")
            .setContentText(text)
            .setContentIntent(openAppIntent())
            .setOngoing(TimerStore.needsService())
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setSound(null)
            .setShowWhen(false)
            .setCategory(
                if (TimerStore.phase == Phase.FINISHED) {
                    NotificationCompat.CATEGORY_ALARM
                } else {
                    NotificationCompat.CATEGORY_PROGRESS
                },
            )
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)

        when {
            restActive -> {
                builder.addAction(action(ACTION_REST_RESTART, "Restart", 28))
                builder.addAction(action(ACTION_REST_STOP, "Stop", 29))
            }
            TimerStore.phase == Phase.RUNNING -> {
                builder.addAction(action(ACTION_PAUSE, "Pause", 21))
                builder.addAction(action(ACTION_STOP, "Stop", 23))
                builder.addAction(action(ACTION_RESTART, "Restart", 24))
            }
            TimerStore.phase == Phase.PAUSED -> {
                builder.addAction(action(ACTION_RESUME, "Resume", 22))
                builder.addAction(action(ACTION_STOP, "Stop", 23))
                builder.addAction(action(ACTION_RESTART, "Restart", 24))
            }
            TimerStore.phase == Phase.FINISHED -> {
                builder.addAction(action(ACTION_REPEAT, "Repeat", 25))
                builder.addAction(action(ACTION_DISMISS, "Stop", 26))
                builder.addAction(action(ACTION_RESET, "Reset", 27))
            }
        }
        return builder.build()
    }

    private fun action(action: String, label: String, request: Int): NotificationCompat.Action {
        return NotificationCompat.Action.Builder(0, label, serviceIntent(action, request)).build()
    }

    private fun serviceIntent(action: String, request: Int): PendingIntent {
        val intent = Intent(this, TimerForegroundService::class.java).setAction(action)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            PendingIntent.getForegroundService(this, request, intent, flags)
        } else {
            PendingIntent.getService(this, request, intent, flags)
        }
    }

    private fun openAppIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            this,
            10,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun notificationManager(): NotificationManager {
        return getSystemService(NOTIFICATION_SERVICE) as NotificationManager
    }

    companion object {
        const val ACTION_APPLY = "com.timerapp.timer_app.APPLY"
        const val ACTION_PAUSE = "com.timerapp.timer_app.PAUSE"
        const val ACTION_RESUME = "com.timerapp.timer_app.RESUME"
        const val ACTION_STOP = "com.timerapp.timer_app.STOP"
        const val ACTION_RESTART = "com.timerapp.timer_app.RESTART"
        const val ACTION_REPEAT = "com.timerapp.timer_app.REPEAT"
        const val ACTION_DISMISS = "com.timerapp.timer_app.DISMISS"
        const val ACTION_RESET = "com.timerapp.timer_app.RESET"
        const val ACTION_REST_RESTART = "com.timerapp.timer_app.REST_RESTART"
        const val ACTION_REST_STOP = "com.timerapp.timer_app.REST_STOP"

        private const val CHANNEL_ID = "timer_silent_v1"
        private const val NOTIFICATION_ID = 42
        private const val TICK_MS = 200L
        private const val VIBRATE_MS = 600L
        private const val PULSE_PERIOD_MS = 1000L
        private const val ALERT_WAKE_MS = 30 * 60 * 1000L

        @Volatile
        var instance: TimerForegroundService? = null

        fun applyFrom(context: Context) {
            val running = instance
            if (running != null) {
                running.applySideEffects()
                return
            }
            if (!TimerStore.needsService()) return
            val intent = Intent(context, TimerForegroundService::class.java).setAction(ACTION_APPLY)
            try {
                ContextCompat.startForegroundService(context, intent)
            } catch (_: Exception) {
                // State is saved. Opening the app reconciles it.
            }
        }
    }
}
