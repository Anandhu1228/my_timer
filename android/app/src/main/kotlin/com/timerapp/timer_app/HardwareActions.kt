package com.timerapp.timer_app

import android.content.Context
import android.os.SystemClock

/**
 * Runs the action assigned to a hardware button. Only while an alert is
 * ringing, and a second press of the same button inside the debounce window
 * is ignored so a held volume key does not repeat Stop or Repeat.
 */
internal object HardwareActions {
    private var lastWhich = ""
    private var lastAt = 0L

    fun perform(context: Context, which: String) {
        TimerStore.ensureLoaded(context)
        if (!TimerStore.isAlerting()) return
        val now = SystemClock.elapsedRealtime()
        if (which == lastWhich && now - lastAt < 500L) return
        lastWhich = which
        lastAt = now
        when (TimerStore.actionFor(which)) {
            "mute" -> mute(context)
            "stop" -> stopRinging(context)
            "repeat" -> repeatRinging(context)
            "start" -> TimerEngine.start(context, TimerStore.totalMs)
            "start_secondary" -> {
                val duration = TimerStore.secondaryMsFor(which)
                if (duration > 0L && TimerStore.phase == Phase.FINISHED) {
                    TimerEngine.startRest(context, duration)
                }
            }
        }
    }

    private fun mute(context: Context) {
        TimerStore.muted = true
        TimerStore.save(context)
        TimerBridge.emit()
        TimerForegroundService.applyFrom(context)
    }

    private fun secondaryRinging(): Boolean {
        return TimerStore.restPhase == RestPhase.FINISHED && TimerStore.restAlertActive
    }

    private fun stopRinging(context: Context) {
        if (secondaryRinging()) {
            TimerEngine.stopRest(context)
        } else {
            TimerEngine.dismiss(context)
        }
    }

    private fun repeatRinging(context: Context) {
        if (secondaryRinging()) {
            TimerEngine.restartRest(context)
        } else {
            TimerEngine.restart(context)
        }
    }
}
