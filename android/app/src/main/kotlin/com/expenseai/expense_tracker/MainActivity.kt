package com.expenseai.expense_tracker

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Telephony
import kotlin.concurrent.thread
import android.provider.BaseColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.expenseai.expense_tracker/notifications"
        private const val EVENT_CHANNEL  = "com.expenseai.expense_tracker/notification_stream"
    }

    // Let Android arbitrate refresh rate without forcing a resolution or
    // changing the user's system-wide display settings.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        val screen = window.decorView.display
        val requested = if (hasFocus && screen != null) {
            val current = screen.mode
            val rates = screen.supportedModes.asSequence()
                .filter { it.physicalWidth == current.physicalWidth &&
                          it.physicalHeight == current.physicalHeight }
                .map { it.refreshRate }
            preferredUiRate(rates)
        } else {
            0f
        }
        val params = window.attributes
        if (params.preferredRefreshRate != requested) {
            params.preferredRefreshRate = requested
            window.attributes = params
        }
    }

    private var smsPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events != null) {
                        // Deliver any notifications buffered while Flutter was not running
                        AppNotificationListenerService.flushPendingToSink(applicationContext, events)
                    }
                    AppNotificationListenerService.eventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    AppNotificationListenerService.eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setAccount" -> try {
                        AppNotificationListenerService.setAccount(applicationContext,call.argument<String>("account"))
                        result.success(null)
                    } catch (_: Exception) { result.error("secure_storage_unavailable","Secure storage unavailable",null) }
                    "acknowledge" -> try {
                        AppNotificationListenerService.acknowledge(applicationContext,
                            call.argument<String>("account")!!,call.argument<String>("id")!!)
                        result.success(null)
                    } catch (_: Exception) { result.error("ack_failed","Acknowledgement failed",null) }
                    "captureHealth" -> try {
                        result.success(AppNotificationListenerService.health(applicationContext))
                    } catch (_: Exception) { result.success(true) }
                    "updateWidget" -> try {
                        val account=call.argument<String>("account")
                        check(account==SecureNativeStore.read(applicationContext,"session").optString("account"))
                        val values=call.argument<Map<String,String>>("values")!!
                        SecureNativeStore.write(applicationContext,"widget",org.json.JSONObject(values))
                        val legacy=getSharedPreferences("FlutterSharedPreferences",MODE_PRIVATE).edit()
                        for (key in values.keys) { legacy.remove("flutter.$key"); legacy.remove("widget_$key") }
                        check(legacy.commit())
                        ExpenseWidget.updateAllWidgets(applicationContext)
                        result.success(null)
                    } catch (_: Exception) { result.error("widget_unavailable","Widget unavailable",null) }
                    "requestSmsAccess" -> requestSmsAccess(result)
                    "hasSmsAccess" -> result.success(checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED)
                    "listenerConnected" -> result.success(AppNotificationListenerService.connected)
                    "retryCapture" -> {
                        AppNotificationListenerService.eventSink?.let { AppNotificationListenerService.flushPendingToSink(applicationContext,it) }
                        result.success(null)
                    }
                    "scanTransactionSms" -> scanTransactionSms(result, (call.argument<Number>("since"))?.toLong())
                    "isPermissionGranted" -> result.success(isNotificationListenerEnabled())
                    "requestPermission" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestSmsAccess(result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
        } else if (smsPermissionResult != null) {
            result.error("sms_permission_pending", "SMS permission request already open", null)
        } else {
            smsPermissionResult = result
            try {
                requestPermissions(arrayOf(Manifest.permission.READ_SMS), 741)
            } catch (_: Exception) {
                smsPermissionResult = null
                result.success(false)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 741) return
        val result = smsPermissionResult
        smsPermissionResult = null
        result?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
    }

    private fun scanTransactionSms(result: MethodChannel.Result, after: Long?) {
        if (checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
            result.error("sms_access_denied", "SMS access is unavailable", null)
            return
        }
        thread {
            try {
                val date = Telephony.Sms.DATE
                val limit = 400
                val since = maxOf(after ?: 0L, System.currentTimeMillis() - 30L * 24 * 60 * 60 * 1000)
                val currency = Regex("(?i)(₹|INR|Rs\\.?)\\s*\\d|\\d\\s*(₹|INR|Rs\\.)")
                val debit = Regex("(?i)\\b(debited|spent|paid|payment|purchase|withdrawn|deducted|debit|sent)\\b")
                val sensitive = Regex("(?i)\\b(otp|verification code|one.time.password|passcode)\\b")
                val messages = mutableListOf<Map<String, Any>>()
                var limitReached = false
                val cursor = contentResolver.query(
                    Telephony.Sms.Inbox.CONTENT_URI,
                    arrayOf(BaseColumns._ID, date, Telephony.Sms.BODY),
                    "$date >= ?",
                    arrayOf(since.toString()),
                    "$date DESC, ${BaseColumns._ID} DESC"
                ) ?: error("SMS inbox unavailable")
                cursor.use {
                    while (it.moveToNext()) {
                        val body = it.getString(2) ?: continue
                        if (!currency.containsMatchIn(body) || !debit.containsMatchIn(body) ||
                            sensitive.containsMatchIn(body)) continue
                        if (messages.size >= limit) {
                            limitReached = true
                            break
                        }
                        messages.add(mapOf("id" to it.getString(0), "date" to it.getLong(1),
                            "body" to body.take(4000)))
                    }
                }
                runOnUiThread {
                    result.success(mapOf("messages" to messages, "limitReached" to limitReached))
                }
            } catch (_: Exception) {
                runOnUiThread { result.error("sms_scan_unavailable", "Could not read SMS", null) }
            }
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        return flat.contains(packageName)
    }
}
