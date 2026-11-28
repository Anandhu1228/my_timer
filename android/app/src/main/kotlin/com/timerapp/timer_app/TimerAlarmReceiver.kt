package com.timerapp.timer_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

/**
 * Fires at the stored end timestamp, including while the device is idle.
 * An exact alarm is allowed to start the foreground service from the background.
 */
class TimerAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        val appContext = context.applicationContext
        try {
            // Keep the CPU awake long enough for the service to take over the alert.
            val powerManager = appContext.getSystemService(Context.POWER_SERVICE) as PowerManager
            powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "timerapp:alarm").apply {
                setReferenceCounted(false)
                acquire(60_000L)
            }
            TimerStore.ensureLoaded(appContext)
            when {
                TimerStore.phase == Phase.RUNNING && TimerStore.remainingMs() <= 0L ->
                    TimerEngine.finish(appContext)
                TimerStore.restPhase == RestPhase.RUNNING && TimerStore.restRemainingMs() <= 0L ->
                    TimerEngine.finishRest(appContext)
                TimerStore.needsService() -> TimerForegroundService.applyFrom(appContext)
            }
        } finally {
            pending.finish()
        }
    }
}
