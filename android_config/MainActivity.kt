package com.uixdev.scanpage

import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.uixdev.scanpage/save_document"
    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    private val createDocument = registerForActivityResult(
        ActivityResultContracts.CreateDocument("application/octet-stream")
    ) { uri: Uri? ->
        val result = pendingResult
        pendingResult = null
        if (uri == null) {
            pendingBytes = null
            result?.success(null)
            return@registerForActivityResult
        }

        try {
            val bytes = pendingBytes ?: throw IllegalStateException("Aucune donnée à enregistrer")
            contentResolver.openOutputStream(uri)?.use { output ->
                output.write(bytes)
                output.flush()
            } ?: throw IllegalStateException("Impossible d'ouvrir le fichier de destination")
            result?.success(uri.toString())
        } catch (error: Exception) {
            result?.error("SAVE_FAILED", error.message, null)
        } finally {
            pendingBytes = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveDocument") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingResult != null) {
                    result.error("SAVE_IN_PROGRESS", "Un enregistrement est déjà en cours", null)
                    return@setMethodCallHandler
                }

                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                if (bytes == null || fileName.isNullOrBlank()) {
                    result.error("INVALID_ARGUMENT", "Fichier ou nom manquant", null)
                    return@setMethodCallHandler
                }

                pendingBytes = bytes
                pendingResult = result
                createDocument.launch(fileName)
            }
    }
}
