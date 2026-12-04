package com.youssef.mizaniyati

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The read-only SMS methods for engines that run without an activity. */
object SmsChannel {
    fun register(ctx: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "mizaniyati/sms").setMethodCallHandler { call, result ->
            val ok = ContextCompat.checkSelfPermission(ctx, Manifest.permission.READ_SMS) ==
                PackageManager.PERMISSION_GRANTED
            when (call.method) {
                "checkPermission" -> result.success(ok)
                "getSms" -> {
                    if (!ok) result.error("no_permission", "READ_SMS not granted", null)
                    else {
                        val since = (call.argument<Number>("sinceMillis") ?: 0L).toLong()
                        val max = (call.argument<Number>("maxCount") ?: 100).toInt()
                        result.success(read(ctx, since, max))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun read(ctx: Context, since: Long, max: Int): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>()
        val cursor = ctx.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf("_id", "address", "body", "date"),
            if (since > 0) "date > ?" else null,
            if (since > 0) arrayOf(since.toString()) else null,
            "date DESC LIMIT $max"
        )
        cursor?.use {
            val idIdx = it.getColumnIndex("_id")
            val addrIdx = it.getColumnIndex("address")
            val bodyIdx = it.getColumnIndex("body")
            val dateIdx = it.getColumnIndex("date")
            while (it.moveToNext()) {
                out.add(hashMapOf(
                    "id" to it.getLong(idIdx),
                    "address" to (it.getString(addrIdx) ?: ""),
                    "body" to (it.getString(bodyIdx) ?: ""),
                    "date" to it.getLong(dateIdx)))
            }
        }
        return out
    }
}
