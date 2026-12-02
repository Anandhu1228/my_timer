package com.timerapp.timer_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel

internal object TimerBridge {
    @Volatile
    var sink: EventChannel.EventSink? = null

    private val main = Handler(Looper.getMainLooper())

    fun emit() {
        if (sink == null) return
        val payload = TimerStore.snapshot()
        main.post {
            try {
                sink?.success(payload)
            } catch (_: Exception) {
                // Flutter already cancelled the stream.
            }
        }
    }
}

internal object AlarmScheduler {
    private const val REQUEST = 100

    private fun pending(context: Context): PendingIntent {
        val intent = Intent(context, TimerAlarmReceiver::class.java)
        return PendingIntent.getBroadcast(
            context,
            REQUEST,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun schedule(context: Context, endElapsed: Long) {
        if (endElapsed <= SystemClock.elapsedRealtime()) return
        val app = context.applicationContext
        val alarmManager = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pendingIntent = pending(app)
        try {
            val exact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                alarmManager.canScheduleExactAlarms()
            } else {
                true
            }
            if (exact) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    endElapsed,
                    pendingIntent,
                )
            } else {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    endElapsed,
                    pendingIntent,
                )
            }
        } catch (_: SecurityException) {
            // The foreground wake lock still compares against the end timestamp.
        }
    }

    fun cancel(context: Context) {
        val app = context.applicationContext
        val alarmManager = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(pending(app))
    }
}

internal object TimerEngine {
    private const val MAX_DURATION_MS = 24 * 60 * 60 * 1000L

    fun reconcile(context: Context) {
        TimerStore.ensureLoaded(context)
        when {
            TimerStore.phase == Phase.RUNNING && TimerStore.remainingMs() <= 0L -> finish(context)
            TimerStore.restPhase == RestPhase.RUNNING && TimerStore.restRemainingMs() <= 0L ->
                finishRest(context)
            TimerStore.needsService() -> TimerForegroundService.applyFrom(context)
        }
    }

    fun start(context: Context, totalMs: Long) {
        if (totalMs <= 0L) return
        val duration = totalMs.coerceAtMost(MAX_DURATION_MS)
        TimerStore.hideRest()
        TimerStore.totalMs = duration
        TimerStore.phase = Phase.RUNNING
        TimerStore.alertActive = false
        TimerStore.muted = false
        TimerStore.pausedRemaining = duration
        TimerStore.endElapsed = SystemClock.elapsedRealtime() + duration
        TimerStore.save(context)
        AlarmScheduler.schedule(context, TimerStore.endElapsed)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun pause(context: Context) {
        TimerStore.ensureLoaded(context)
        if (TimerStore.phase != Phase.RUNNING) return
        val remaining = TimerStore.remainingMs()
        if (remaining <= 0L) {
            finish(context)
            return
        }
        TimerStore.phase = Phase.PAUSED
        TimerStore.pausedRemaining = remaining
        TimerStore.endElapsed = 0L
        TimerStore.alertActive = false
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun resume(context: Context) {
        TimerStore.ensureLoaded(context)
        if (TimerStore.phase != Phase.PAUSED) return
        val remaining = TimerStore.pausedRemaining
        if (remaining <= 0L) {
            finish(context)
            return
        }
        TimerStore.phase = Phase.RUNNING
        TimerStore.alertActive = false
        TimerStore.endElapsed = SystemClock.elapsedRealtime() + remaining
        TimerStore.save(context)
        AlarmScheduler.schedule(context, TimerStore.endElapsed)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun restart(context: Context) {
        TimerStore.ensureLoaded(context)
        start(context, TimerStore.totalMs)
    }

    fun stop(context: Context) {
        TimerStore.ensureLoaded(context)
        TimerStore.hideRest()
        TimerStore.phase = Phase.SETUP
        TimerStore.alertActive = false
        TimerStore.muted = false
        TimerStore.endElapsed = 0L
        TimerStore.pausedRemaining = 0L
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun dismiss(context: Context) {
        TimerStore.ensureLoaded(context)
        TimerStore.phase = Phase.FINISHED
        TimerStore.alertActive = false
        TimerStore.muted = false
        TimerStore.endElapsed = 0L
        TimerStore.hideRest()
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun reset(context: Context) {
        stop(context)
    }

    fun finish(context: Context) {
        TimerStore.ensureLoaded(context)
        if (TimerStore.phase == Phase.FINISHED) return
        TimerStore.phase = Phase.FINISHED
        TimerStore.alertActive = true
        TimerStore.muted = false
        TimerStore.endElapsed = 0L
        TimerStore.pausedRemaining = 0L
        TimerStore.restPhase = RestPhase.SETUP
        TimerStore.restAlertActive = false
        TimerStore.restEndElapsed = 0L
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun startRest(context: Context, totalMs: Long) {
        TimerStore.ensureLoaded(context)
        if (totalMs <= 0L || TimerStore.phase != Phase.FINISHED) return
        val duration = totalMs.coerceAtMost(MAX_DURATION_MS)
        TimerStore.restTotalMs = duration
        TimerStore.restPhase = RestPhase.RUNNING
        TimerStore.restAlertActive = false
        TimerStore.restEndElapsed = SystemClock.elapsedRealtime() + duration
        TimerStore.alertActive = false
        TimerStore.muted = false
        TimerStore.save(context)
        AlarmScheduler.schedule(context, TimerStore.restEndElapsed)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun restartRest(context: Context) {
        TimerStore.ensureLoaded(context)
        startRest(context, TimerStore.restTotalMs)
    }

    fun stopRest(context: Context) {
        TimerStore.ensureLoaded(context)
        TimerStore.hideRest()
        TimerStore.muted = false
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun finishRest(context: Context) {
        TimerStore.ensureLoaded(context)
        if (TimerStore.restPhase == RestPhase.FINISHED) return
        TimerStore.restPhase = RestPhase.FINISHED
        TimerStore.restAlertActive = true
        TimerStore.muted = false
        TimerStore.restEndElapsed = 0L
        TimerStore.alertActive = false
        TimerStore.save(context)
        AlarmScheduler.cancel(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    fun setAudioEnabled(context: Context, enabled: Boolean) {
        TimerStore.ensureLoaded(context)
        TimerStore.audioEnabled = enabled
        TimerStore.save(context)
        TimerBridge.emit()
        if (TimerStore.needsService()) {
            TimerForegroundService.applyFrom(context)
        }
    }
}
