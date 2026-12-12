package com.uixdev.scanpage

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.uixdev.scanpage/save_document"
    private val createDocumentRequestCode = 7412

    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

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

                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/octet-stream"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    startActivityForResult(intent, createDocumentRequestCode)
                } catch (error: Exception) {
                    pendingBytes = null
                    pendingResult = null
                    result.error("SAVE_FAILED", error.message, null)
                }
            }
    }

    @Deprecated("Utilisé pour le sélecteur de destination Android")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != createDocumentRequestCode) return

        val result = pendingResult
        val bytes = pendingBytes
        pendingResult = null
        pendingBytes = null

        if (resultCode != Activity.RESULT_OK) {
            result?.success(null)
            return
        }

        val uri: Uri? = data?.data
        if (uri == null || bytes == null) {
            result?.error("SAVE_FAILED", "Destination ou contenu manquant", null)
            return
        }

        try {
            contentResolver.openOutputStream(uri, "w")?.use { output ->
                output.write(bytes)
                output.flush()
            } ?: throw IllegalStateException("Impossible d'ouvrir le fichier de destination")
            result?.success(uri.toString())
        } catch (error: Exception) {
            result?.error("SAVE_FAILED", error.message, null)
        }
    }
}
