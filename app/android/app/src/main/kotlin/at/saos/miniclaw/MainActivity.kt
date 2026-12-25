package at.saos.miniclaw

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private class PendingExport(val bytes: ByteArray, val result: MethodChannel.Result)

    private var pending: PendingExport? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miniclaw/export")
            .setMethodCallHandler { call, result ->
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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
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

    private companion object {
        const val EXPORT_REQUEST = 4711
    }
}
