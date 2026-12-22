package com.lumi.academy.lumi

import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/**
 * Postcards of the island. Saving needs no permission: MediaStore from Android 10 on,
 * the system document picker before that.
 */
class PhotoSaver(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    fun save(bytes: ByteArray, name: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            inBackground(result) { insert(bytes, name) }
            return
        }
        if (pending != null) {
            result.error("busy", "A file dialog is already open", null)
            return
        }
        pending = result
        pendingBytes = bytes
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/png"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, REQ_PHOTO)
    }

    fun onPicked(uri: Uri?) {
        val result = pending ?: return
        val bytes = pendingBytes
        pending = null
        pendingBytes = null
        if (uri == null || bytes == null) {
            result.success(false)
            return
        }
        inBackground(result) { write(uri, bytes) }
    }

    fun share(bytes: ByteArray, name: String, result: MethodChannel.Result) {
        val dir = File(activity.cacheDir, "postcards")
        thread {
            val uri = runCatching {
                // only the newest postcard stays in the cache
                dir.deleteRecursively()
                if (!dir.mkdirs()) throw IOException("No cache folder")
                val file = File(dir, File(name).name)
                file.writeBytes(bytes)
                FileProvider.getUriForFile(activity, "${activity.packageName}.photos", file)
            }
            activity.runOnUiThread {
                uri.mapCatching {
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, it)
                        clipData = ClipData.newRawUri(null, it)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    activity.startActivity(Intent.createChooser(send, null))
                }.fold({ result.success(true) }, { result.error("share", it.message, null) })
            }
        }
    }

    private fun insert(bytes: ByteArray, name: String) {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/LUMI")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: throw IOException("No gallery")
        try {
            write(uri, bytes)
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            // never leave half a picture in the gallery
            resolver.delete(uri, null, null)
            throw e
        }
    }

    private fun write(uri: Uri, bytes: ByteArray) {
        val out = activity.contentResolver.openOutputStream(uri) ?: throw IOException("Cannot write")
        out.use { it.write(bytes) }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Unit) {
        thread {
            val done = runCatching(work)
            activity.runOnUiThread {
                done.fold({ result.success(true) }, { result.error("io", it.message, null) })
            }
        }
    }

    companion object {
        const val REQ_PHOTO = 4103
    }
}
