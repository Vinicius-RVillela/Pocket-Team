package br.pocketteam.pocket_team

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.util.Random
import java.util.UUID
import kotlin.concurrent.thread

/** O teste de ida e volta por Bluetooth, com um computador já pareado no sistema. */
class Bluetooth(private val tela: Activity, mensageiro: BinaryMessenger) {
    private val servico = UUID.fromString("7b1e6c52-3f0a-4d8e-9a51-8c2d6f4e1b90")
    private var esperando: (() -> Unit)? = null
    private var negado: MethodChannel.Result? = null

    init {
        MethodChannel(mensageiro, "pocketteam/bt").setMethodCallHandler { chamada, resposta ->
            when (chamada.method) {
                "pareados" -> comPermissao(resposta) { pareados(resposta) }
                "testar" -> comPermissao(resposta) { testar(chamada.arguments as String, resposta) }
                else -> resposta.notImplemented()
            }
        }
    }

    private fun comPermissao(resposta: MethodChannel.Result, fazer: () -> Unit) {
        if (tela.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED) {
            fazer()
        } else if (esperando != null) {
            resposta.error("permissão", "Responda primeiro o pedido que está na tela.", null)
        } else {
            esperando = fazer
            negado = resposta
            tela.requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PEDIDO)
        }
    }

    fun respondeu(pedido: Int, respostas: IntArray) {
        if (pedido != PEDIDO) return
        if (respostas.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            esperando?.invoke()
        } else {
            negado?.error("permissão", "Sem a permissão de dispositivos próximos não há Bluetooth.", null)
        }
        esperando = null
        negado = null
    }

    private fun adaptador() = (tela.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    @SuppressLint("MissingPermission")
    private fun pareados(resposta: MethodChannel.Result) {
        val a = adaptador()
        if (a == null || !a.isEnabled) {
            resposta.error("desligado", "Ligue o Bluetooth do celular.", null)
            return
        }
        resposta.success(a.bondedDevices.map { mapOf("nome" to (it.name ?: it.address), "endereco" to it.address) })
    }

    @SuppressLint("MissingPermission")
    private fun testar(endereco: String, resposta: MethodChannel.Result) {
        val principal = Handler(Looper.getMainLooper())
        thread {
            var passo = "preparar"
            var recebido = 0
            try {
                val tomada = adaptador().getRemoteDevice(endereco).createRfcommSocketToServiceRecord(servico)
                // Nenhum passo pode ficar preso para sempre: fechar a tomada solta a leitura.
                val prazo = Runnable { runCatching { tomada.close() } }
                principal.postDelayed(prazo, 90_000)
                try {
                    tomada.use {
                        passo = "conectar"
                        var t = System.nanoTime()
                        it.connect()
                        val conectar = (System.nanoTime() - t) / 1_000_000
                        val entra = DataInputStream(it.inputStream)
                        val sai = it.outputStream

                        passo = "ida e volta pequena"
                        t = System.nanoTime()
                        val pouco = ByteArray(32) { n -> n.toByte() }
                        repeat(10) {
                            sai.write(pouco)
                            sai.flush()
                            val veio = ByteArray(pouco.size)
                            entra.readFully(veio)
                            check(veio.contentEquals(pouco)) { "voltou diferente" }
                        }
                        val pequena = (System.nanoTime() - t) / 10_000_000

                        passo = "256 KB de ida e volta"
                        val muito = ByteArray(256 * 1024).also { b -> Random(1).nextBytes(b) }
                        t = System.nanoTime()
                        var falha: Throwable? = null
                        val envio = thread {
                            runCatching {
                                for (de in muito.indices step 4096) sai.write(muito, de, minOf(4096, muito.size - de))
                                sai.flush()
                            }.onFailure { e -> falha = e }
                        }
                        val veio = ByteArray(muito.size)
                        while (recebido < veio.size) {
                            val n = entra.read(veio, recebido, veio.size - recebido)
                            check(n >= 0) { "a conexão fechou" }
                            recebido += n
                        }
                        envio.join()
                        falha?.let { e -> throw e }
                        check(veio.contentEquals(muito)) { "voltou diferente" }
                        val tudo = (System.nanoTime() - t) / 1_000_000

                        val texto = "Funcionou.\nConectar: $conectar ms\nIda e volta: $pequena ms\n" +
                            "256 KB para lá e para cá: $tudo ms (${512_000 / maxOf(tudo, 1)} KB/s)"
                        principal.post { resposta.success(texto) }
                    }
                } finally {
                    principal.removeCallbacks(prazo)
                }
            } catch (e: Throwable) {
                principal.post { resposta.error(passo, "Falhou em: $passo (voltaram ${recebido / 1024} de 256 KB)\n$e", null) }
            }
        }
    }

    private companion object {
        const val PEDIDO = 4711
    }
}
