package io.github.usersigma.nowhitewriter

import android.Manifest
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "io.github.usersigma.nowhitewriter/platform"
        private const val REQUEST_CODE_LEGACY_STORAGE = 4102
    }

    private var pendingLegacyPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasStoragePermission" -> result.success(hasStoragePermission())
            "requestStoragePermission" -> requestStoragePermission(result)
            "getPublicDocumentsPath" -> result.success(getPublicDocumentsPath())
            "getPublicDownloadsPath" -> result.success(getPublicDownloadsPath())
            "shareFile" -> {
                val path = call.argument<String>("path")
                val mimeType = call.argument<String>("mimeType")
                val subject = call.argument<String>("subject")
                result.success(shareFile(path, mimeType, subject))
            }
            "openExternalUrl" -> {
                val url = call.argument<String>("url")
                result.success(openExternalUrl(url))
            }
            else -> result.notImplemented()
        }
    }

    private fun hasStoragePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            val readGranted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.READ_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            val writeGranted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            readGranted && writeGranted
        }
    }

    private fun requestStoragePermission(result: MethodChannel.Result) {
        if (hasStoragePermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val launched = try {
                val appIntent = Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:$packageName"),
                )
                startActivity(appIntent)
                true
            } catch (_: Exception) {
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                    true
                } catch (_: Exception) {
                    false
                }
            }
            result.success(launched)
            return
        }

        pendingLegacyPermissionResult?.success(false)
        pendingLegacyPermissionResult = result
        try {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE,
                ),
                REQUEST_CODE_LEGACY_STORAGE,
            )
        } catch (_: Exception) {
            pendingLegacyPermissionResult = null
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == REQUEST_CODE_LEGACY_STORAGE) {
            val pending = pendingLegacyPermissionResult
            pendingLegacyPermissionResult = null
            pending?.success(hasStoragePermission())
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        pendingLegacyPermissionResult?.success(false)
        pendingLegacyPermissionResult = null
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    private fun getPublicDocumentsPath(): String? {
        return try {
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
                ?.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun getPublicDownloadsPath(): String? {
        return try {
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                ?.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun shareFile(rawPath: String?, rawMimeType: String?, rawSubject: String?): Boolean {
        val trimmedPath = rawPath?.trim()
        if (trimmedPath.isNullOrEmpty()) return false
        return try {
            val file = File(trimmedPath).canonicalFile
            if (!file.exists() || !file.isFile) return false
            if (!isAllowedShareFile(file)) return false

            val mimeType = rawMimeType?.trim()?.takeIf { it.isNotEmpty() } ?: "*/*"
            val subject = rawSubject?.trim()?.takeIf { it.isNotEmpty() }
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)

            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                if (subject != null) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = ClipData.newRawUri(subject ?: file.name, uri)
            }
            val chooser = Intent.createChooser(sendIntent, subject ?: file.name).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooser)
            true
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun isAllowedShareFile(canonicalFile: File): Boolean {
        val allowedRoots = listOfNotNull(
            try {
                Environment.getExternalStorageDirectory()?.canonicalFile
            } catch (_: Exception) {
                null
            },
            try {
                filesDir?.canonicalFile
            } catch (_: Exception) {
                null
            },
            try {
                cacheDir?.canonicalFile
            } catch (_: Exception) {
                null
            },
        )
        return allowedRoots.any { root -> isInsideDirectory(canonicalFile, root) }
    }

    private fun isInsideDirectory(file: File, root: File): Boolean {
        val rootPath = root.path
        val prefix = if (rootPath.endsWith(File.separator)) {
            rootPath
        } else {
            rootPath + File.separator
        }
        return file.path.startsWith(prefix)
    }

    private fun openExternalUrl(rawUrl: String?): Boolean {
        val trimmed = rawUrl?.trim()
        if (trimmed.isNullOrEmpty()) return false
        return try {
            val uri = Uri.parse(trimmed)
            if (uri.scheme != "https" || uri.host.isNullOrBlank()) {
                return false
            }
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
