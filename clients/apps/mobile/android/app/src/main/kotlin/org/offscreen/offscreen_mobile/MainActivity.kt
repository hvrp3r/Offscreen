package org.offscreen.offscreen_mobile

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

private const val MAX_SHARED_BYTES = 200L * 1024 * 1024

/** Hands over to Dart what other apps share with this one. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var shared: Intent? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Restored or reopened from the recent apps, the share was seen before.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !old) keep(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (keep(intent)) channel?.invokeMethod("shared", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.offscreen/share").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") take(result) else result.notImplemented()
            }
        }
    }

    private fun keep(intent: Intent): Boolean {
        if (intent.action != Intent.ACTION_SEND) return false
        shared = intent
        return true
    }

    private fun take(result: MethodChannel.Result) {
        val intent = shared ?: return result.success(null)
        shared = null
        val file = sharedFile(intent)
        if (file == null) {
            result.success(mapOf("text" to intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()))
            return
        }
        thread {
            val answer = copy(file, intent.type)
            runOnUiThread { result.success(answer) }
        }
    }

    private fun sharedFile(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    private fun copy(uri: Uri, type: String?): Map<String, String> {
        // A file URI could name the private files of this app.
        if (uri.scheme != "content") return mapOf("error" to "unreadable")
        return try {
            val folder = File(cacheDir, "shared")
            folder.deleteRecursively()
            folder.mkdirs()
            val target = File(folder, fileName(uri, type))
            var total = 0L
            checkNotNull(contentResolver.openInputStream(uri)).use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (total <= MAX_SHARED_BYTES) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        output.write(buffer, 0, read)
                    }
                }
            }
            if (total > MAX_SHARED_BYTES) {
                target.delete()
                mapOf("error" to "tooLarge")
            } else {
                mapOf("path" to target.path, "name" to target.name)
            }
        } catch (_: Exception) {
            // The other app decides what reading its file does.
            mapOf("error" to "unreadable")
        }
    }

    private fun fileName(uri: Uri, type: String?): String {
        val given = contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        val safe = (given ?: "audio")
            .replace(Regex("""[\\/:*?"<>|\p{Cntrl}]"""), "_")
            .takeLast(120)
            .trimStart('.')
            .ifEmpty { "audio" }
        if (safe.contains('.')) return safe
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type)
        return if (extension == null) safe else "$safe.$extension"
    }
}
