package com.example.trackit_mobile2

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "trackit/upi")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uri = Uri.parse(call.arguments as? String ?: "")
                if (uri.scheme != "upi" || uri.host != "pay") {
                    result.error("invalid_link", "Invalid UPI payment link.", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_VIEW, uri)
                if (intent.resolveActivity(packageManager) == null) {
                    result.error("no_apps", "No UPI app is installed.", null)
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent.createChooser(intent, "Choose a UPI app"))
                    result.success(null)
                } catch (e: ActivityNotFoundException) {
                    result.error("launch_failed", "Could not open a UPI app.", null)
                }
            }
    }
}
