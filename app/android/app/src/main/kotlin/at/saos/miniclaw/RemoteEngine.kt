package at.saos.miniclaw

import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.plugin.common.MethodChannel

/**
 * Empfängt Befehle vom Desktop (`remoteMain` in `main.dart`), auch wenn die App
 * zu ist. Hängt am Dienst der Bedienungshilfen, den Android am Leben hält.
 */
class RemoteEngine(service: BixbyKeyService) {
    private val engine: FlutterEngine
    private val main = Handler(Looper.getMainLooper())
    private val sender = WhatsAppSender(service)

    init {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(service.applicationContext)
        loader.ensureInitializationComplete(service.applicationContext, null)
        engine = FlutterEngine(service.applicationContext)
        val phone = PhoneChannel(service, activity = null)
        MethodChannel(engine.dartExecutor.binaryMessenger, "miniclaw/phone").setMethodCallHandler { call, result ->
            when {
                // Ohne Zugriff bleibt es still, statt die Einstellungen zu öffnen.
                call.method == "recentMessages" -> result.success(WhatsAppListener.read())
                !sender.handle(call, result) -> phone.onMethodCall(call, result)
            }
        }
        val news = MethodChannel(engine.dartExecutor.binaryMessenger, "miniclaw/messages")
        WhatsAppListener.onMessages = { main.post { news.invokeMethod("changed", null) } }
        engine.dartExecutor.executeDartEntrypoint(DartEntrypoint(loader.findAppBundlePath(), "remoteMain"))
    }

    fun close() {
        WhatsAppListener.onMessages = null
        main.removeCallbacksAndMessages(null)
        sender.close()
        engine.destroy()
    }
}
