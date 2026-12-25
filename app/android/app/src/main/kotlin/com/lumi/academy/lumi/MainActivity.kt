package com.lumi.academy.lumi

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Backup export / import through the system document picker (no storage permission needed),
 * postcards for the gallery and the share sheet, and the home screen widget.
 */
class MainActivity : FlutterActivity() {
    private val photos = PhotoSaver(this)
    private var widgetChannel: MethodChannel? = null

    private var pending: MethodChannel.Result? = null
    private var pendingContent: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumi/backup").setMethodCallHandler { call, result ->
            if (pending != null) {
                result.error("busy", "A file dialog is already open", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "export" -> {
                    pending = result
                    pendingContent = call.argument<String>("content") ?: ""
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = call.argument<String>("mime") ?: "application/json"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "lumi-backup.json")
                    }
                    startActivityForResult(intent, REQ_EXPORT)
                }
                "import" -> {
                    pending = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(intent, REQ_IMPORT)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumi/photo").setMethodCallHandler { call, result ->
            val bytes = call.argument<ByteArray>("bytes")
            val name = call.argument<String>("name") ?: "LUMI.png"
            when {
                bytes == null -> result.error("empty", "No picture", null)
                call.method == "save" -> photos.save(bytes, name, result)
                call.method == "share" -> photos.share(bytes, name, result)
                else -> result.notImplemented()
            }
        }
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumi/widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        LumiWidget.store(this@MainActivity, call.argument<String>("json") ?: "{}")
                        result.success(LumiWidget.refresh(this@MainActivity))
                    }
                    // which button of the widget opened the app; asked once per start
                    "opened" -> {
                        result.success(intent?.let { asked(it) })
                        intent?.removeExtra(LumiWidget.EXTRA_OPEN)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val open = asked(intent) ?: return
        intent.removeExtra(LumiWidget.EXTRA_OPEN)
        widgetChannel?.invokeMethod("open", open)
    }

    /** Reopening from "recent apps" replays the old intent; a button is pressed only once. */
    private fun asked(intent: Intent): String? =
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) null
        else intent.getStringExtra(LumiWidget.EXTRA_OPEN)

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PhotoSaver.REQ_PHOTO) {
            photos.onPicked(if (resultCode == Activity.RESULT_OK) data?.data else null)
            return
        }
        if (requestCode != REQ_EXPORT && requestCode != REQ_IMPORT) return
        val result = pending ?: return
        pending = null
        val content = pendingContent
        pendingContent = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            if (requestCode == REQ_EXPORT) {
                contentResolver.openOutputStream(uri, "wt")?.use { it.write((content ?: "").toByteArray(Charsets.UTF_8)) }
                result.success(true)
            } else {
                val text = contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) }
                result.success(text)
            }
        } catch (e: Exception) {
            result.error("io", e.message, null)
        }
    }

    companion object {
        private const val REQ_EXPORT = 4101
        private const val REQ_IMPORT = 4102
    }
}
