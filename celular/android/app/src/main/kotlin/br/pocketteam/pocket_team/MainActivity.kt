package br.pocketteam.pocket_team

import android.content.Intent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Entrega ao aplicativo o link `pocketteam://parear` lido pela câmera. */
class MainActivity : FlutterActivity() {
    private var canal: MethodChannel? = null
    private var inicial: String? = null
    private var bluetooth: Bluetooth? = null

    override fun onRequestPermissionsResult(pedido: Int, nomes: Array<out String>, respostas: IntArray) {
        super.onRequestPermissionsResult(pedido, nomes, respostas)
        bluetooth?.respondeu(pedido, respostas)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bluetooth = Bluetooth(this, flutterEngine.dartExecutor.binaryMessenger)
        // Vendo a câmera, a tela do celular não apaga sozinha.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pocketteam/tela")
            .setMethodCallHandler { chamada, resposta ->
                if (chamada.method == "acesa") {
                    if (chamada.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    resposta.success(null)
                } else {
                    resposta.notImplemented()
                }
            }
        // Reaberto pela lista de recentes, o link antigo vem de novo: não repete o pareamento.
        val recente = (intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        inicial = if (recente) null else intent?.dataString
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pocketteam/link").apply {
            setMethodCallHandler { chamada, resposta ->
                if (chamada.method == "inicial") {
                    resposta.success(inicial)
                    inicial = null
                } else {
                    resposta.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.dataString?.let { canal?.invokeMethod("link", it) }
    }
}
