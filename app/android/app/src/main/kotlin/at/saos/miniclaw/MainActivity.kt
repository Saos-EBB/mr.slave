package at.saos.miniclaw

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private class PendingExport(val bytes: ByteArray, val result: MethodChannel.Result)

    private var pending: PendingExport? = null
    private val phone = PhoneChannel(this, activity = this)
    private var pendingOpen: MethodChannel.Result? = null
    private var talkPressed = false
    private var headphones: HeadphonesChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Nach dem Drehen oder Wiederherstellen kommt derselbe Intent nochmal.
        if (savedInstanceState == null) noteTalkKey(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteTalkKey(intent)
    }

    private fun noteTalkKey(intent: Intent) {
        if (intent.action == ACTION_TALK) talkPressed = true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        headphones = HeadphonesChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miniclaw/talk")
            .setMethodCallHandler { call, result ->
                if (call.method != "take") return@setMethodCallHandler result.notImplemented()
                result.success(talkPressed)
                talkPressed = false
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miniclaw/phone").setMethodCallHandler(phone)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miniclaw/export")
            .setMethodCallHandler { call, result ->
                if (call.method == "open") return@setMethodCallHandler openFile(result)
                if (call.method != "save") return@setMethodCallHandler result.notImplemented()
                pending?.result?.success(false)
                pending = PendingExport(call.argument<ByteArray>("bytes")!!, result)
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                startActivityForResult(intent, EXPORT_REQUEST)
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        headphones?.close()
        headphones = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        phone.onPermissionResult(requestCode, grantResults)
    }

    private fun openFile(result: MethodChannel.Result) {
        pendingOpen?.success(null)
        pendingOpen = result
        // Android 9 kennt den Typ von .json-Dateien oft nicht, deshalb alle.
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        startActivityForResult(intent, OPEN_REQUEST)
    }

    private fun onFileChosen(resultCode: Int, data: Intent?) {
        val result = pendingOpen ?: return
        pendingOpen = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        try {
            val input = contentResolver.openInputStream(uri) ?: throw IOException("Datei nicht lesbar")
            result.success(input.use { it.readBytes() })
        } catch (e: IOException) {
            result.error("open", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == OPEN_REQUEST) return onFileChosen(resultCode, data)
        if (requestCode != EXPORT_REQUEST) {
            @Suppress("DEPRECATION")
            return super.onActivityResult(requestCode, resultCode, data)
        }
        val export = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return export.result.success(false)
        try {
            val out = contentResolver.openOutputStream(uri) ?: throw IOException("Datei nicht beschreibbar")
            out.use { it.write(export.bytes) }
            export.result.success(true)
        } catch (e: IOException) {
            export.result.error("export", e.message, null)
        }
    }

    companion object {
        const val ACTION_TALK = "at.saos.miniclaw.TALK"
        private const val EXPORT_REQUEST = 4711
        private const val OPEN_REQUEST = 4712
    }
}
