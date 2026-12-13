package io.github.friesi23.mhabit

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ANIMATION_SCALE_CHANNEL = "global.app.animation/scale_stream"
        private const val STICKY_CHANNEL = "mhabit/sticky_notification"
    }

    private var animationScaleHandler: AnimationScaleStreamHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        animationScaleHandler?.dispose()
        val handler = AnimationScaleStreamHandler(contentResolver)
        animationScaleHandler = handler

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger, ANIMATION_SCALE_CHANNEL
        ).setStreamHandler(handler)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, STICKY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(stickyStatus())
                "openAppNotificationSettings" -> {
                    openAppNotificationSettings()
                    result.success(null)
                }
                "openChannelSettings" -> {
                    openChannelSettings(call.argument<String>("channelId"))
                    result.success(null)
                }
                "openAppDetails" -> {
                    launchSettings(appDetailsIntent())
                    result.success(null)
                }
                "openExactAlarmSettings" -> {
                    openExactAlarmSettings()
                    result.success(null)
                }
                "requestIgnoreBatteryOptimizations" -> {
                    result.success(requestIgnoreBatteryOptimizations())
                }
                "openBatterySettings" -> {
                    launchSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun launchSettings(intent: Intent) {
        try {
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: ActivityNotFoundException) {
            // This phone has no such settings page; ignore.
        } catch (e: SecurityException) {
            // ignore
        }
    }

    private fun appDetailsIntent(): Intent =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.parse("package:$packageName"))

    private fun openAppNotificationSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            launchSettings(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            )
        } else {
            launchSettings(appDetailsIntent())
        }
    }

    private fun openChannelSettings(channelId: String?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !channelId.isNullOrEmpty()) {
            launchSettings(
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
            )
        } else {
            openAppNotificationSettings()
        }
    }

    /**
     * Shows the system's own one-tap dialog "Allow the app to run in the
     * background without restriction?". Returns true when the dialog was
     * opened, false when the app is already exempt or the phone has no such
     * dialog.
     */
    private fun requestIgnoreBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (power.isIgnoringBatteryOptimizations(packageName)) return false
        return try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    .setData(Uri.parse("package:$packageName"))
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: SecurityException) {
            false
        }
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            launchSettings(
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
                    .setData(Uri.parse("package:$packageName"))
            )
        } else {
            launchSettings(appDetailsIntent())
        }
    }

    private fun stickyStatus(): Map<String, Any> {
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notificationsEnabled =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                notificationManager.areNotificationsEnabled()
            } else {
                true
            }
        val exactAlarmsAllowed =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
            } else {
                true
            }
        val ignoringBattery =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                (getSystemService(Context.POWER_SERVICE) as PowerManager)
                    .isIgnoringBatteryOptimizations(packageName)
            } else {
                true
            }
        return mapOf(
            "notificationsEnabled" to notificationsEnabled,
            "exactAlarmsAllowed" to exactAlarmsAllowed,
            "ignoringBatteryOptimizations" to ignoringBattery,
            "sdkInt" to Build.VERSION.SDK_INT
        )
    }

    override fun onDestroy() {
        animationScaleHandler?.dispose()
        animationScaleHandler = null
        super.onDestroy()
    }
}
