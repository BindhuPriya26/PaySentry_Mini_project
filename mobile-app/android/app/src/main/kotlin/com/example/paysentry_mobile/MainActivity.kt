package com.example.paysentry_mobile

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var notificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SMS_PERMISSION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasReceiveSmsPermission" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                            checkSelfPermission(Manifest.permission.RECEIVE_SMS) ==
                            PackageManager.PERMISSION_GRANTED
                    )
                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    "hasNotificationPermission" -> result.success(hasNotificationPermission())
                    "startSmsMonitoringService" -> startSmsMonitoringService(result)
                    "stopSmsMonitoringService" -> {
                        stopService(SmsMonitoringForegroundService.intent(this))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success(true)
            return
        }
        if (notificationPermissionResult != null) {
            result.error(
                "notification_permission_request_in_progress",
                "A notification permission request is already in progress.",
                null
            )
            return
        }
        notificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST_CODE
        )
    }

    private fun startSmsMonitoringService(result: MethodChannel.Result) {
        if (!hasNotificationPermission()) {
            result.error(
                "notification_permission_required",
                "Allow notifications to start SMS monitoring.",
                null
            )
            return
        }
        try {
            SmsMonitoringForegroundService.start(this)
            result.success(true)
        } catch (error: SecurityException) {
            result.error("sms_monitoring_start_failed", error.message, null)
        } catch (error: IllegalStateException) {
            result.error("sms_monitoring_start_failed", error.message, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            notificationPermissionResult?.success(
                grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            )
            notificationPermissionResult = null
        }
    }

    private companion object {
        const val SMS_PERMISSION_CHANNEL = "com.paysentry.mobile/sms_permissions"
        const val NOTIFICATION_PERMISSION_REQUEST_CODE = 1003
    }
}
