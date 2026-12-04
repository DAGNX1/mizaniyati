package com.youssef.mizaniyati

import android.Manifest
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        @Volatile var foreground = false
        @Volatile var appBg: MethodChannel? = null
    }

    override fun onResume() {
        super.onResume()
        foreground = true
    }

    override fun onPause() {
        foreground = false
        super.onPause()
    }

    private var pickResult: MethodChannel.Result? = null
    private val pickReq = 9918

    private val channelName = "mizaniyati/sms"
    private val smsReqCode = 9917
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        appBg = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mizaniyati/bg")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mizaniyati/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveBackup" -> {
                        try {
                            val name = call.argument<String>("name") ?: "mizaniyati-backup.json"
                            val content = call.argument<String>("content") ?: ""
                            val overwrite = call.argument<Boolean>("overwrite") ?: false
                            var uri: android.net.Uri? = null
                            if (overwrite) {
                                contentResolver.query(
                                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                                    arrayOf(MediaStore.MediaColumns._ID),
                                    MediaStore.MediaColumns.DISPLAY_NAME + "=?",
                                    arrayOf(name), null
                                )?.use {
                                    if (it.moveToFirst()) {
                                        uri = android.content.ContentUris.withAppendedId(
                                            MediaStore.Downloads.EXTERNAL_CONTENT_URI, it.getLong(0))
                                    }
                                }
                            }
                            if (uri == null) {
                                val values = ContentValues().apply {
                                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                                    put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
                                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                                }
                                uri = contentResolver.insert(
                                    MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                            }
                            val u = uri
                            if (u != null && overwrite) {
                                // Remove older backup files so storage never fills up.
                                try {
                                    contentResolver.query(
                                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                                        arrayOf(MediaStore.MediaColumns._ID),
                                        MediaStore.MediaColumns.DISPLAY_NAME + " LIKE ? AND " +
                                            MediaStore.MediaColumns.DISPLAY_NAME + " NOT IN (?, ?)",
                                        arrayOf("mizaniyati-%backup%", "mizaniyati-backup-1.json", "mizaniyati-backup-2.json"), null
                                    )?.use {
                                        while (it.moveToNext()) {
                                            try {
                                                contentResolver.delete(
                                                    android.content.ContentUris.withAppendedId(
                                                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                                                        it.getLong(0)), null, null)
                                            } catch (_: Exception) {}
                                        }
                                    }
                                } catch (_: Exception) {}
                            }
                            if (u == null) {
                                result.error("save_failed", "insert failed", null)
                            } else {
                                contentResolver.openOutputStream(u, "wt")?.use {
                                    it.write(content.toByteArray(Charsets.UTF_8))
                                }
                                result.success(name)
                            }
                        } catch (e: Exception) {
                            result.error("save_failed", e.message, null)
                        }
                    }
                    "getTimeZone" -> {
                        result.success(java.util.TimeZone.getDefault().id)
                    }
                    "openNotificationSettings" -> {
                        try {
                            val i = Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("open_failed", e.message, null)
                        }
                    }
                    "saveImage" -> {
                        try {
                            val name = call.argument<String>("name") ?: "report.png"
                            val b64 = call.argument<String>("base64") ?: ""
                            val share = call.argument<Boolean>("share") ?: false
                            val bytes = android.util.Base64.decode(b64, android.util.Base64.DEFAULT)
                            contentResolver.delete(
                                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                                MediaStore.MediaColumns.DISPLAY_NAME + "=?",
                                arrayOf(name)
                            )
                            val values = ContentValues().apply {
                                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                                put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
                                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                            }
                            val u = contentResolver.insert(
                                MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                            if (u == null) {
                                result.error("save_failed", "insert failed", null)
                            } else {
                                contentResolver.openOutputStream(u, "wt")?.use { it.write(bytes) }
                                if (share) {
                                    val send = Intent(Intent.ACTION_SEND).apply {
                                        type = "image/png"
                                        putExtra(Intent.EXTRA_STREAM, u)
                                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                    val chooser = Intent.createChooser(send, null)
                                    chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    startActivity(chooser)
                                }
                                result.success(name)
                            }
                        } catch (e: Exception) {
                            result.error("save_failed", e.message, null)
                        }
                    }
                    "openUrl" -> {
                        try {
                            val i = Intent(Intent.ACTION_VIEW,
                                android.net.Uri.parse(call.argument<String>("url") ?: ""))
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("open_failed", e.message, null)
                        }
                    }
                    "pickBackup" -> {
                        if (pickResult != null) {
                            result.error("busy", "picker open", null)
                        } else {
                            pickResult = result
                            val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                            }
                            startActivityForResult(i, pickReq)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkPermission" -> result.success(hasSmsPermission())
                    "checkReceive" -> result.success(
                        ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) ==
                            PackageManager.PERMISSION_GRANTED)
                    "requestPermission" -> {
                        if (hasSmsPermission() && ContextCompat.checkSelfPermission(
                                this, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else if (pendingResult != null) {
                            result.error("busy", "permission request in progress", null)
                        } else {
                            pendingResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS),
                                smsReqCode
                            )
                        }
                    }
                    "getSms" -> {
                        if (!hasSmsPermission()) {
                            result.error("no_permission", "READ_SMS not granted", null)
                        } else {
                            val since =
                                (call.argument<Number>("sinceMillis") ?: 0L).toLong()
                            val max =
                                (call.argument<Number>("maxCount") ?: 500).toInt()
                            result.success(readInbox(since, max))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == pickReq) {
            val res = pickResult
            pickResult = null
            if (res != null) {
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    res.success(null)
                } else {
                    try {
                        val text = contentResolver.openInputStream(uri)?.use {
                            it.readBytes().toString(Charsets.UTF_8)
                        }
                        res.success(text)
                    } catch (e: Exception) {
                        res.error("read_failed", e.message, null)
                    }
                }
            }
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun hasSmsPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == smsReqCode) {
            // The app works with READ_SMS alone; RECEIVE_SMS only adds instant notices.
            val granted = hasSmsPermission()
            pendingResult?.success(granted)
            pendingResult = null
        }
    }

    private fun readInbox(sinceMillis: Long, maxCount: Int): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>()
        val projection = arrayOf("_id", "address", "body", "date")
        val selection = if (sinceMillis > 0) "date > ?" else null
        val args = if (sinceMillis > 0) arrayOf(sinceMillis.toString()) else null
        val cursor = contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            selection,
            args,
            "date DESC LIMIT $maxCount"
        )
        cursor?.use {
            val idIdx = it.getColumnIndex("_id")
            val addrIdx = it.getColumnIndex("address")
            val bodyIdx = it.getColumnIndex("body")
            val dateIdx = it.getColumnIndex("date")
            while (it.moveToNext()) {
                out.add(
                    hashMapOf(
                        "id" to it.getLong(idIdx),
                        "address" to (it.getString(addrIdx) ?: ""),
                        "body" to (it.getString(bodyIdx) ?: ""),
                        "date" to it.getLong(dateIdx)
                    )
                )
            }
        }
        return out
    }
}
