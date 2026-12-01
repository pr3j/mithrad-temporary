package com.mithrad.mithrad

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Environment
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.File
import java.io.FileOutputStream
import java.io.InputStreamReader
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val BIOMETRIC_CHANNEL = "com.mithrad.mithrad/biometric"
    private val FILE_CHANNEL = "com.mithrad.mithrad/file_picker"
    private var fileResult: MethodChannel.Result? = null
    private var exportResult: MethodChannel.Result? = null
    private var imageResult: MethodChannel.Result? = null
    private var exportBytes: String? = null
    private lateinit var importLauncher: ActivityResultLauncher<Intent>
    private lateinit var exportLauncher: ActivityResultLauncher<Intent>
    private lateinit var imageLauncher: ActivityResultLauncher<Intent>

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        importLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            val fr = fileResult
            if (result.resultCode == Activity.RESULT_OK && fr != null) {
                val uri = result.data?.data
                if (uri != null) {
                    val activity = this@MainActivity
                    Thread {
                        try {
                            val cr = activity.applicationContext.contentResolver
                            val inputStream = cr.openInputStream(uri)
                            val reader = BufferedReader(InputStreamReader(inputStream))
                            val text = reader.readText()
                            reader.close()
                            activity.runOnUiThread { fr.success(text) }
                        } catch (e: Exception) {
                            activity.runOnUiThread { fr.error("READ_ERROR", e.message, null) }
                        }
                    }.start()
                } else {
                    fr.error("NO_FILE", "No file selected", null)
                }
            } else {
                fileResult?.error("CANCELLED", "User cancelled", null)
            }
        }

        exportLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK) {
                val uri = result.data?.data
                if (uri != null && exportBytes != null) {
                    try {
                        val contentResolver = applicationContext.contentResolver
                        val outputStream = contentResolver.openOutputStream(uri)
                        outputStream?.bufferedWriter()?.use { it.write(exportBytes!!) }
                        exportResult?.success(uri.toString())
                    } catch (e: Exception) {
                        exportResult?.error("WRITE_ERROR", e.message, null)
                    }
                } else {
                    exportResult?.error("NO_FILE", "No file selected", null)
                }
            } else {
                exportResult?.error("CANCELLED", "User cancelled", null)
            }
        }

        imageLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            val ir = imageResult
            if (result.resultCode == Activity.RESULT_OK && ir != null) {
                val uri = result.data?.data
                if (uri != null) {
                    val activity = this@MainActivity
                    Thread {
                        try {
                            val cr = activity.applicationContext.contentResolver
                            val outFile = File(activity.cacheDir, "img_${System.currentTimeMillis()}")
                            cr.openInputStream(uri)?.use { input ->
                                outFile.outputStream().use { output ->
                                    input.copyTo(output)
                                }
                            }
                            if (outFile.exists() && outFile.length() > 0) {
                                activity.runOnUiThread { ir.success(outFile.absolutePath) }
                            } else {
                                activity.runOnUiThread { ir.error("NO_FILE", "Could not read image", null) }
                            }
                        } catch (e: Exception) {
                            activity.runOnUiThread { ir.error("PICK_ERROR", e.message, null) }
                        }
                    }.start()
                } else {
                    ir.success(null)
                }
            } else {
                imageResult?.success(null)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BIOMETRIC_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "authenticate" -> {
                    val title = call.argument<String>("title") ?: "Biometric Login"
                    val subtitle = call.argument<String>("subtitle") ?: "Verify your identity"
                    authenticate(result, title, subtitle)
                }
                "canAuthenticate" -> {
                    result.success(canAuthenticate())
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickFile" -> {
                    fileResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/csv", "text/plain"))
                    }
                    importLauncher.launch(intent)
                }
                "exportFile" -> {
                    val filename = call.argument<String>("filename") ?: "export"
                    val content = call.argument<String>("content") ?: ""
                    exportResult = result
                    exportBytes = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = if (filename.endsWith(".csv")) "text/csv" else "application/json"
                        putExtra(Intent.EXTRA_TITLE, filename)
                    }
                    exportLauncher.launch(intent)
                }
                "pickImage" -> {
                    imageResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/*"
                    }
                    imageLauncher.launch(intent)
                }
                "openFile" -> {
                    val path = call.argument<String>("path") ?: ""
                    try {
                        val file = File(path)
                        if (file.exists()) {
                            // Copy to cache dir so FileProvider can serve it (cache-path is declared)
                            val cacheCopy = File(cacheDir, "view_${file.name}")
                            if (!cacheCopy.exists()) {
                                file.inputStream().use { input ->
                                    cacheCopy.outputStream().use { output ->
                                        input.copyTo(output)
                                    }
                                }
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                cacheCopy
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "image/*")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            if (intent.resolveActivity(packageManager) != null) {
                                startActivity(intent)
                                result.success(true)
                            } else {
                                val fallbackIntent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, "*/*")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(fallbackIntent)
                                result.success(true)
                            }
                        } else {
                            result.error("FILE_NOT_FOUND", "File not found: $path", null)
                        }
                    } catch (e: ActivityNotFoundException) {
                        result.error("NO_VIEWER", "No app available to open this file", null)
                    } catch (e: Exception) {
                        result.error("OPEN_ERROR", e.message, null)
                    }
                }
                "openUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_URL_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun canAuthenticate(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val mgr = BiometricManager.from(this)
            mgr.canAuthenticate(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.BIOMETRIC_WEAK
            ) == BiometricManager.BIOMETRIC_SUCCESS
        } else {
            false
        }
    }

    private fun authenticate(result: MethodChannel.Result, title: String, subtitle: String) {
        if (!canAuthenticate()) {
            result.error("BIOMETRIC_UNAVAILABLE", "No biometric hardware or enrollment found", null)
            return
        }

        val executor = Executors.newSingleThreadExecutor()
        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setNegativeButtonText("Cancel")
            .build()

        val biometricPrompt = BiometricPrompt(this, executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result0: BiometricPrompt.AuthenticationResult) {
                    result.success(true)
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    result.error("BIOMETRIC_ERROR", errString.toString(), null)
                }

                override fun onAuthenticationFailed() {
                    result.error("BIOMETRIC_FAILED", "Authentication failed", null)
                }
            })

        biometricPrompt.authenticate(promptInfo)
    }
}
