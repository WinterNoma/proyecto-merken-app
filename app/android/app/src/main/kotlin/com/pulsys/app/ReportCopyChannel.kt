package com.pulsys.app

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

internal class ReportCopyChannel(activity: Activity, messenger: BinaryMessenger) {
    private var channel: MethodChannel? = MethodChannel(messenger, "com.pulsys.app/reports")
    private val application = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private var activity: Activity? = activity
    private var operation: Operation? = null

    init {
        channel?.setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "saveExportCopy") {
            result.notImplemented()
            return
        }
        if (activeOperation != null) {
            result.error("busy", null, null)
            return
        }

        val arguments = call.arguments as? Map<*, *>
        val path = arguments?.get("path") as? String
        val bytes = when (val value = arguments?.get("bytes")) {
            is Int -> value.toLong()
            is Long -> value
            else -> null
        }
        if (path == null || bytes == null || bytes <= 0) {
            result.error("storage_error", null, null)
            return
        }

        val request = Operation(result)
        operation = request
        activeOperation = request
        runInBackground(
            { ReportCopySource.fromReceipt(application.noBackupFilesDir, path, bytes) },
        ) { source ->
            if (operation === request && source != null) {
                chooseDestination(request, source)
            } else {
                finish(request, Outcome.STORAGE_ERROR)
            }
        }
    }

    @Suppress("DEPRECATION") // FlutterActivity does not expose AndroidX activity-result launchers.
    private fun chooseDestination(request: Operation, source: ReportCopySource) {
        val owner = activity
        if (owner == null || owner.isFinishing || owner.isDestroyed) {
            finish(request, Outcome.STORAGE_ERROR)
            return
        }
        val requestCode = nextPickerRequestCode()
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        }
        request.picker = Picker(requestCode, source)
        try {
            owner.startActivityForResult(intent, requestCode)
        } catch (_: Exception) {
            finish(request, Outcome.STORAGE_ERROR)
        }
    }

    fun onPickerResult(requestCode: Int, resultCode: Int, destination: Uri?): Boolean {
        val request = operation ?: return false
        val picker = request.picker ?: return false
        if (picker.requestCode != requestCode) return false

        request.picker = null
        when {
            resultCode == Activity.RESULT_CANCELED -> finish(request, Outcome.CANCELLED)
            resultCode != Activity.RESULT_OK || destination?.scheme != ContentResolver.SCHEME_CONTENT ->
                finish(request, Outcome.STORAGE_ERROR)
            else -> runInBackground(
                { picker.source.copyTo(application.contentResolver, destination) },
            ) { copied ->
                finish(request, if (copied == null) Outcome.STORAGE_ERROR else Outcome.SAVED)
            }
        }
        return true
    }

    fun close() {
        channel?.setMethodCallHandler(null)
        channel = null
        activity = null
        val request = operation ?: return
        if (request.picker != null) {
            finish(request, Outcome.STORAGE_ERROR)
        } else {
            operation = null
            request.reply(Outcome.STORAGE_ERROR)
        }
    }

    private fun <T : Any> runInBackground(work: () -> T, onComplete: (T?) -> Unit) {
        thread(name = "Pulsys report copy") {
            val outcome = try {
                work()
            } catch (_: Exception) {
                null
            }
            main.post { onComplete(outcome) }
        }
    }

    private fun finish(request: Operation, outcome: Outcome) {
        if (activeOperation === request) activeOperation = null
        if (operation === request) {
            operation = null
            request.reply(outcome)
        }
    }

    private class Operation(private var replyTo: MethodChannel.Result?) {
        var picker: Picker? = null

        fun reply(outcome: Outcome) {
            val result = replyTo ?: return
            replyTo = null
            when (outcome) {
                Outcome.SAVED -> result.success("saved")
                Outcome.CANCELLED -> result.success("cancelled")
                Outcome.STORAGE_ERROR -> result.error("storage_error", null, null)
            }
        }
    }

    private enum class Outcome { SAVED, CANCELLED, STORAGE_ERROR }

    private data class Picker(val requestCode: Int, val source: ReportCopySource)

    private companion object {
        // Picker results can outlive an Activity. Keep request codes across instances.
        var pickerRequestCode = 0x5200
        var activeOperation: Operation? = null

        fun nextPickerRequestCode(): Int {
            val current = pickerRequestCode
            pickerRequestCode = if (current == 0x5fff) 0x5200 else current + 1
            return current
        }
    }
}
