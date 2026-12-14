package com.pulsys.app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var reportCopy: ReportCopyChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.pulsys.app/environment").setMethodCallHandler { call, result ->
            if (call.method == "getEnvironment") {
                result.success(
                    mapOf(
                        "privateDirectory" to noBackupFilesDir.absolutePath,
                        "appVersion" to packageManager.getPackageInfo(packageName, 0).versionName,
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
        reportCopy = ReportCopyChannel(this, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        reportCopy?.close()
        reportCopy = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION") // FlutterActivity provides the legacy picker callback.
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (reportCopy?.onPickerResult(requestCode, resultCode, data?.data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}
