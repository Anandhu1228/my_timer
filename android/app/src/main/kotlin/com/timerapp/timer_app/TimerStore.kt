package com.timerapp.timer_app

import android.content.Context
import android.os.SystemClock
import java.util.Locale

internal object Phase {
    const val SETUP = "setup"
    const val RUNNING = "running"
    const val PAUSED = "paused"
    const val FINISHED = "finished"
}

internal object RestPhase {
    const val HIDDEN = "hidden"
    const val SETUP = "setup"
    const val RUNNING = "running"
    const val FINISHED = "finished"
}

/**
 * Process-wide timer state. End times use [SystemClock.elapsedRealtime]
 * so a delayed tick cannot accumulate drift.
 */
internal object TimerStore {
    private const val PREFS = "timer_state"

    var phase: String = Phase.SETUP
    var totalMs: Long = 0L
    var endElapsed: Long = 0L
    var pausedRemaining: Long = 0L
    var alertActive: Boolean = false

    var restPhase: String = RestPhase.HIDDEN
    var restTotalMs: Long = 0L
    var restEndElapsed: Long = 0L
    var restAlertActive: Boolean = false

    var audioEnabled: Boolean = false
    var primaryAudio: String = ""
    var restAudio: String = ""
    var muted: Boolean = false
    var powerAction: String = "mute"
    var volumeUpAction: String = "mute"
    var volumeDownAction: String = "mute"
    var powerSecondaryMs: Long = 0L
    var volumeUpSecondaryMs: Long = 0L
    var volumeDownSecondaryMs: Long = 0L

    private var loaded = false

    fun ensureLoaded(context: Context) {
        if (loaded) return
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        phase = prefs.getString("phase", Phase.SETUP) ?: Phase.SETUP
        totalMs = prefs.getLong("totalMs", 0L)
        endElapsed = prefs.getLong("endElapsed", 0L)
        pausedRemaining = prefs.getLong("pausedRemaining", 0L)
        alertActive = prefs.getBoolean("alertActive", false)
        restPhase = prefs.getString("restPhase", RestPhase.HIDDEN) ?: RestPhase.HIDDEN
        restTotalMs = prefs.getLong("restTotalMs", 0L)
        restEndElapsed = prefs.getLong("restEndElapsed", 0L)
        restAlertActive = prefs.getBoolean("restAlertActive", false)
        audioEnabled = prefs.getBoolean("audioEnabled", false)
        primaryAudio = prefs.getString("primaryAudio", "") ?: ""
        restAudio = prefs.getString("restAudio", "") ?: ""
        muted = prefs.getBoolean("muted", false)
        powerAction = prefs.getString("powerAction", "mute") ?: "mute"
        volumeUpAction = prefs.getString("volumeUpAction", "mute") ?: "mute"
        volumeDownAction = prefs.getString("volumeDownAction", "mute") ?: "mute"
        powerSecondaryMs = prefs.getLong("powerSecondaryMs", 0L)
        volumeUpSecondaryMs = prefs.getLong("volumeUpSecondaryMs", 0L)
        volumeDownSecondaryMs = prefs.getLong("volumeDownSecondaryMs", 0L)
        loaded = true
    }

    fun save(context: Context) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString("phase", phase)
            .putLong("totalMs", totalMs)
            .putLong("endElapsed", endElapsed)
            .putLong("pausedRemaining", pausedRemaining)
            .putBoolean("alertActive", alertActive)
            .putString("restPhase", restPhase)
            .putLong("restTotalMs", restTotalMs)
            .putLong("restEndElapsed", restEndElapsed)
            .putBoolean("restAlertActive", restAlertActive)
            .putBoolean("audioEnabled", audioEnabled)
            .putString("primaryAudio", primaryAudio)
            .putString("restAudio", restAudio)
            .putBoolean("muted", muted)
            .putString("powerAction", powerAction)
            .putString("volumeUpAction", volumeUpAction)
            .putString("volumeDownAction", volumeDownAction)
            .putLong("powerSecondaryMs", powerSecondaryMs)
            .putLong("volumeUpSecondaryMs", volumeUpSecondaryMs)
            .putLong("volumeDownSecondaryMs", volumeDownSecondaryMs)
            .commit()
    }

    fun remainingMs(): Long {
        return when (phase) {
            Phase.RUNNING -> (endElapsed - SystemClock.elapsedRealtime()).coerceAtLeast(0L)
            Phase.PAUSED -> pausedRemaining.coerceAtLeast(0L)
            else -> 0L
        }
    }

    fun restRemainingMs(): Long {
        return if (restPhase == RestPhase.RUNNING) {
            (restEndElapsed - SystemClock.elapsedRealtime()).coerceAtLeast(0L)
        } else {
            0L
        }
    }

    /** Primary alert, unless a rest countdown or rest alert has taken over. */
    fun isAlerting(): Boolean {
        if (restPhase == RestPhase.FINISHED && restAlertActive) return true
        if (restPhase == RestPhase.RUNNING) return false
        return phase == Phase.FINISHED && alertActive
    }

    fun alertSlot(): String {
        return if (restPhase == RestPhase.FINISHED && restAlertActive) "rest" else "primary"
    }

    fun audioFor(slot: String): String {
        return if (slot == "rest") restAudio else primaryAudio
    }

    fun needsService(): Boolean {
        return phase == Phase.RUNNING ||
            phase == Phase.PAUSED ||
            restPhase == RestPhase.RUNNING ||
            isAlerting()
    }

    fun hideRest() {
        restPhase = RestPhase.HIDDEN
        restAlertActive = false
        restEndElapsed = 0L
    }

    fun snapshot(): Map<String, Any> {
        return mapOf(
            "phase" to phase,
            "remainingMs" to remainingMs().toInt(),
            "totalMs" to totalMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            "alertActive" to alertActive,
            "restPhase" to restPhase,
            "restRemainingMs" to restRemainingMs().toInt(),
            "restTotalMs" to restTotalMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            "restAlertActive" to restAlertActive,
            "audioEnabled" to audioEnabled,
            "primaryAudio" to primaryAudio.isNotEmpty(),
            "restAudio" to restAudio.isNotEmpty(),
            "muted" to muted,
            "powerAction" to powerAction,
            "volumeUpAction" to volumeUpAction,
            "volumeDownAction" to volumeDownAction,
            "powerSecondaryMs" to powerSecondaryMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            "volumeUpSecondaryMs" to volumeUpSecondaryMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            "volumeDownSecondaryMs" to volumeDownSecondaryMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
        )
    }

    fun actionFor(which: String): String {
        return when (which) {
            "power" -> powerAction
            "volumeUp" -> volumeUpAction
            "volumeDown" -> volumeDownAction
            else -> ""
        }
    }

    fun secondaryMsFor(which: String): Long {
        return when (which) {
            "power" -> powerSecondaryMs
            "volumeUp" -> volumeUpSecondaryMs
            "volumeDown" -> volumeDownSecondaryMs
            else -> 0L
        }
    }

    fun setKeyAction(which: String, action: String, secondaryMs: Long): Boolean {
        if (which != "power" && which != "volumeUp" && which != "volumeDown") return false
        if (action != "mute" &&
            action != "stop" &&
            action != "repeat" &&
            action != "start" &&
            action != "start_secondary"
        ) {
            return false
        }
        if (action == "start_secondary" && secondaryMs <= 0L) return false
        val stored = if (action == "start_secondary") secondaryMs else 0L
        when (which) {
            "power" -> {
                powerAction = action
                powerSecondaryMs = stored
            }
            "volumeUp" -> {
                volumeUpAction = action
                volumeUpSecondaryMs = stored
            }
            else -> {
                volumeDownAction = action
                volumeDownSecondaryMs = stored
            }
        }
        return true
    }

    /** Same rounding as `countdownSeconds` in lib/time_format.dart. */
    fun format(ms: Long): String {
        val sec = if (ms <= 0L) 0L else (ms + 999) / 1000
        val hours = sec / 3600
        val minutes = (sec % 3600) / 60
        val seconds = sec % 60
        return String.format(Locale.US, "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
