package com.youssef.mizaniyati

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import androidx.core.content.ContextCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Wakes when an SMS arrives. If the app is open, it asks the running app to
 * scan. Otherwise it starts a headless Flutter engine that runs the same
 * import code as the app (Dart entry point smsBackground) and then posts the
 * notification. If anything fails, nothing is lost: the app scans the inbox
 * again the next time it opens.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.READ_SMS)
            != PackageManager.PERMISSION_GRANTED) return
        val pending = goAsync()
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        // Give the system a moment to write the message to the inbox.
        main.postDelayed({
            try {
                val live = MainActivity.appBg
                if (MainActivity.foreground && live != null) {
                    live.invokeMethod("smsArrived", null)
                    pending.finish()
                } else {
                    runHeadless(app, main, pending)
                }
            } catch (e: Throwable) {
                try { pending.finish() } catch (_: Throwable) {}
            }
        }, 1500)
    }

    private fun runHeadless(app: Context, main: Handler, pending: PendingResult) {
        var finished = false
        var engine: FlutterEngine? = null
        fun finish() {
            if (finished) return
            finished = true
            try { engine?.destroy() } catch (_: Throwable) {}
            try { pending.finish() } catch (_: Throwable) {}
        }
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)
            val e = FlutterEngine(app)
            engine = e
            val messenger = e.dartExecutor.binaryMessenger
            MethodChannel(messenger, "mizaniyati/bg").setMethodCallHandler { call, result ->
                if (call.method == "done") {
                    result.success(true)
                    main.post { finish() }
                } else result.notImplemented()
            }
            SmsChannel.register(app, messenger)
            e.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "smsBackground"))
            // Hard stop before the system gives up on the broadcast.
            main.postDelayed({ finish() }, 8500)
        } catch (t: Throwable) {
            finish()
        }
    }
}
