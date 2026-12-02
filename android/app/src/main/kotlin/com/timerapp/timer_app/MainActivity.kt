package com.timerapp.timer_app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingPick: MethodChannel.Result? = null
    private var pendingSlot: String = "primary"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TimerStore.ensureLoaded(applicationContext)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotificationPermission" -> requestNotificationPermission(result)
                "getState" -> {
                    TimerEngine.reconcile(this)
                    result.success(TimerStore.snapshot())
                }
                "start" -> {
                    TimerEngine.start(this, totalFrom(call))
                    result.success(TimerStore.snapshot())
                }
                "pause" -> {
                    TimerEngine.pause(this)
                    result.success(TimerStore.snapshot())
                }
                "resume" -> {
                    TimerEngine.resume(this)
                    result.success(TimerStore.snapshot())
                }
                "stop" -> {
                    TimerEngine.stop(this)
                    result.success(TimerStore.snapshot())
                }
                "restart", "repeat" -> {
                    TimerEngine.restart(this)
                    result.success(TimerStore.snapshot())
                }
                "dismissAlert" -> {
                    TimerEngine.dismiss(this)
                    result.success(TimerStore.snapshot())
                }
                "reset" -> {
                    TimerEngine.reset(this)
                    result.success(TimerStore.snapshot())
                }
                "startRest" -> {
                    TimerEngine.startRest(this, totalFrom(call))
                    result.success(TimerStore.snapshot())
                }
                "restartRest" -> {
                    TimerEngine.restartRest(this)
                    result.success(TimerStore.snapshot())
                }
                "stopRest" -> {
                    TimerEngine.stopRest(this)
                    result.success(TimerStore.snapshot())
                }
                "ignoreRest" -> {
                    TimerEngine.stopRest(this)
                    result.success(TimerStore.snapshot())
                }
                "setAudioEnabled" -> {
                    TimerEngine.setAudioEnabled(this, call.argument<Boolean>("enabled") == true)
                    result.success(TimerStore.snapshot())
                }
                "setKeyAction" -> {
                    val key = call.argument<String>("key") ?: ""
                    val action = call.argument<String>("action") ?: ""
                    val secondaryMs = when (val raw = call.argument<Any>("secondaryMs")) {
                        is Int -> raw.toLong()
                        is Long -> raw
                        is Number -> raw.toLong()
                        else -> 0L
                    }
                    if (TimerStore.setKeyAction(key, action, secondaryMs)) {
                        TimerStore.save(this)
                    }
                    result.success(TimerStore.snapshot())
                }
                "setAlertWindow" -> {
                    val on = call.argument<Boolean>("on") == true
                    runOnUiThread { applyAlertWindow(on) }
                    result.success(null)
                }
                "pickAudio" -> pickAudio(call.argument<String>("slot") ?: "primary", result)
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                TimerBridge.sink = events
            }

            override fun onCancel(arguments: Any?) {
                TimerBridge.sink = null
            }
        })
    }

    private fun totalFrom(call: MethodCall): Long {
        return when (val raw = call.argument<Any>("totalMs")) {
            is Int -> raw.toLong()
            is Long -> raw
            is Number -> raw.toLong()
            else -> TimerStore.totalMs
        }
    }

    private fun pickAudio(slot: String, result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.success(TimerStore.snapshot())
            return
        }
        pendingSlot = if (slot == "rest") "rest" else "primary"
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQUEST_AUDIO)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_AUDIO) return
        val pending = pendingPick
        pendingPick = null
        val uri = data?.data
        if (resultCode == Activity.RESULT_OK && uri != null) {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (_: SecurityException) {
                // The grant from the picker still covers this session.
            }
            if (pendingSlot == "rest") {
                TimerStore.restAudio = uri.toString()
            } else {
                TimerStore.primaryAudio = uri.toString()
            }
            TimerStore.save(this)
            if (TimerStore.isAlerting() && TimerStore.alertSlot() == pendingSlot) {
                TimerForegroundService.applyFrom(this)
            }
        }
        pending?.success(TimerStore.snapshot())
        TimerBridge.emit()
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.success(false)
            return
        }
        pendingPermission = result
        @Suppress("DEPRECATION")
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFICATIONS) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermission?.success(granted)
        pendingPermission = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        TimerStore.ensureLoaded(applicationContext)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN &&
            event.repeatCount == 0 &&
            TimerStore.isAlerting()
        ) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    HardwareActions.perform(this, "volumeUp")
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    HardwareActions.perform(this, "volumeDown")
                    return true
                }
                KeyEvent.KEYCODE_POWER -> {
                    HardwareActions.perform(this, "power")
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun applyAlertWindow(on: Boolean) {
        if (on) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    companion object {
        private const val METHOD_CHANNEL = "com.timerapp.timer_app/timer"
        private const val EVENT_CHANNEL = "com.timerapp.timer_app/timer_events"
        private const val REQUEST_NOTIFICATIONS = 4401
        private const val REQUEST_AUDIO = 4402
    }
}
