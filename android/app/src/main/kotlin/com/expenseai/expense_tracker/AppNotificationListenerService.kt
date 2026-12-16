package com.expenseai.expense_tracker

import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

class AppNotificationListenerService : NotificationListenerService() {
    companion object {
        @Volatile var connected = false
        var eventSink: EventChannel.EventSink? = null
        private var failed=false
        @Synchronized fun setAccount(context: Context, account: String?) {
            val widgetPrefs=context.getSharedPreferences("FlutterSharedPreferences",Context.MODE_PRIVATE)
            val widgetLegacy=JSONObject()
            val editor=widgetPrefs.edit()
            for (key in listOf("today_spend","monthly_spend","budget_remaining","budget_percent","top_category")) {
                for (prefix in listOf("flutter.","widget_")) {
                    val name="$prefix$key"
                    if (widgetPrefs.contains(name)) {
                        widgetLegacy.put(name,widgetPrefs.all[name])
                        editor.remove(name)
                    }
                }
            }
            if (widgetLegacy.length()>0) {
                SecureNativeStore.write(context,"legacy_widget",widgetLegacy)
                check(editor.commit())
            }
            val prefs=context.getSharedPreferences("pending_notifications",Context.MODE_PRIVATE)
            val old=prefs.getString("queue",null)
            if (old!=null) {
                SecureNativeStore.write(context,"legacy_quarantine",JSONObject().put("queue",old))
                check(prefs.edit().remove("queue").commit())
            }
            val prior=SecureNativeStore.read(context,"session").optString("account","")
            SecureNativeStore.write(context,"session",JSONObject().put("account",account?:""))
            if (prior!=(account?:"")) {
                SecureNativeStore.write(context,"widget",JSONObject())
                ExpenseWidget.updateAllWidgets(context)
            }
        }
        @Synchronized fun flushPendingToSink(context: Context,sink: EventChannel.EventSink) {
            try {
                val account=SecureNativeStore.read(context,"session").optString("account","")
                if (account.isEmpty()) return
                val queue=SecureNativeStore.read(context,"inbox_$account").optJSONArray("queue")?:JSONArray()
                for (i in 0 until queue.length()) {
                    val item=queue.getJSONObject(i)
                    sink.success(mapOf("id" to item.getString("id"),"account" to account,
                        "package" to item.getString("package"),"title" to item.getString("title"),
                        "body" to item.getString("body"),"time" to item.getLong("time")))
                }
            } catch (_: Exception) { failed=true }
        }
        @Synchronized fun acknowledge(context: Context,account: String,id: String) {
            val state=SecureNativeStore.read(context,"inbox_$account")
            val queue=state.optJSONArray("queue")?:JSONArray()
            val remaining=JSONArray()
            for (i in 0 until queue.length()) {
                val item=queue.getJSONObject(i)
                if (item.getString("id")!=id) remaining.put(item)
            }
            SecureNativeStore.write(context,"inbox_$account",state.put("queue",remaining))
        }
        @Synchronized fun health(context: Context): Boolean {
            val account=SecureNativeStore.read(context,"session").optString("account","")
            return failed || SecureNativeStore.read(context,"legacy_quarantine").has("queue") ||
                (account.isNotEmpty() && SecureNativeStore.read(context,"inbox_$account").optBoolean("overflow",false))
        }
    }
    override fun onListenerConnected() { connected = true }
    override fun onListenerDisconnected() { connected = false }
    override fun onDestroy() { connected = false; super.onDestroy() }
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn==null) return
        val extras = sbn.notification.extras
        val title = extras.getCharSequence(android.app.Notification.EXTRA_TITLE)?.toString().orEmpty()
        val body = PaymentAlert.body(
            sbn.packageName, title,
            extras.getCharSequence(android.app.Notification.EXTRA_TEXT)?.toString().orEmpty(),
            extras.getCharSequence(android.app.Notification.EXTRA_BIG_TEXT)?.toString().orEmpty()
        ) ?: return
        try {
            synchronized(Companion) {
                val account=SecureNativeStore.read(this,"session").optString("account","")
                if (account.isEmpty()) return
                val state=SecureNativeStore.read(this,"inbox_$account")
                val queue=state.optJSONArray("queue")?:JSONArray()
                if (queue.length()>=200) {
                    SecureNativeStore.write(this,"inbox_$account",state.put("overflow",true))
                    return
                }
                // Redelivery of the same Android post must reuse its receipt.
                val fingerprint = "${sbn.key}|${sbn.postTime}|$title|$body"
                val id = MessageDigest.getInstance("SHA-256").digest(fingerprint.toByteArray())
                    .joinToString("") { "%02x".format(it) }
                queue.put(JSONObject().put("id","alert:$id").put("package",sbn.packageName)
                    .put("title",title.take(500)).put("body",body.take(4000)).put("time",sbn.postTime))
                SecureNativeStore.write(this,"inbox_$account",state.put("queue",queue))
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                eventSink?.let { flushPendingToSink(applicationContext,it) }
            }
        } catch (_: Exception) { failed=true }
    }
}
