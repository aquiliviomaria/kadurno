package dev.kadurno.kadurno

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private val saveRequest = 4721

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Only opens a dialler or a message composer; never calls or sends silently.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.kadurno/contacts")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") { result.notImplemented(); return@setMethodCallHandler }
                val phone = call.argument<String>("phone") ?: ""
                if (!Regex("^\\+[1-9][0-9]{7,14}$").matches(phone)) {
                    result.error("phone", "Telefone inválido.", null); return@setMethodCallHandler
                }
                val body = call.argument<String>("message") ?: ""
                val intent = when (call.argument<String>("action")) {
                    "call" -> Intent(Intent.ACTION_DIAL, Uri.parse("tel:$phone"))
                    "sms" -> Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$phone")).putExtra("sms_body", body)
                    "whatsapp" -> Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/${phone.drop(1)}?text=${Uri.encode(body)}"))
                    else -> { result.error("action", "Acção inválida.", null); return@setMethodCallHandler }
                }
                try {
                    startActivity(intent)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("unavailable", "Não existe uma aplicação disponível para esta acção.", null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.kadurno/files")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFile") { result.notImplemented(); return@setMethodCallHandler }
                if (pending != null) { result.error("busy", "Já existe uma gravação em curso.", null); return@setMethodCallHandler }
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.size > 64 * 1024 * 1024) {
                    result.error("invalid", "Ficheiro inválido ou demasiado grande.", null)
                    return@setMethodCallHandler
                }
                pending = result
                pendingBytes = bytes
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = call.argument<String>("mime") ?: "application/octet-stream"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "kadurno.backup")
                    }
                    startActivityForResult(intent, saveRequest)
                } catch (e: Exception) {
                    pending = null; pendingBytes = null
                    result.error("save", "Não foi possível abrir o selector de ficheiros.", null)
                }
            }
    }
    @Deprecated("Activity result compatibility with FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != saveRequest) return
        val reply = pending ?: return
        val bytes = pendingBytes
        pending = null; pendingBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) { reply.success(false); return }
        Thread {
            try {
                val output = contentResolver.openOutputStream(uri, "wt") ?: throw IllegalStateException()
                output.use { it.write(bytes) }
                runOnUiThread { reply.success(true) }
            } catch (e: Exception) {
                runOnUiThread { reply.error("save", "Não foi possível guardar o ficheiro.", null) }
            }
        }.start()
    }
}
