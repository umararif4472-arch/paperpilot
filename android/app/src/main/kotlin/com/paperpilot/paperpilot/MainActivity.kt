package com.paperpilot.paperpilot

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/// PaperPilot native PDF operations (fully offline, Android built-ins).
/// Pages are rendered with PdfRenderer and rewritten with PdfDocument —
/// ideal for scanned documents, which are PaperPilot's main content.
class MainActivity : FlutterActivity() {

    private val mainHandler = Handler(Looper.getMainLooper())

    // --- Incoming files ("Open with" / share sheet) ---
    // Files from the launch intent wait here until Dart asks;
    // files arriving while the app runs go through the stream.
    private var initialIncoming: List<Map<String, String>> = emptyList()
    private var incomingSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        initialIncoming = extractIncoming(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val files = extractIncoming(intent)
        if (files.isNotEmpty()) {
            val sink = incomingSink
            if (sink != null) {
                mainHandler.post { sink.success(files) }
            } else {
                initialIncoming = files
            }
        }
    }

    /// Copies every file Uri on the intent into the cache folder
    /// and returns [{path, name}] maps Dart can import directly.
    private fun extractIncoming(intent: Intent?): List<Map<String, String>> {
        if (intent == null) return emptyList()
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris.add(it) }
                    ?: intent.data?.let { uris.add(it) }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                    ?.let { uris.addAll(it) }
            }
            else -> return emptyList()
        }
        return uris.mapNotNull { uri -> copyToCache(uri) }
    }

    private fun copyToCache(uri: Uri): Map<String, String>? {
        return try {
            if (uri.scheme == "file") {
                val f = File(uri.path ?: return null)
                return mapOf("path" to f.absolutePath, "name" to f.name)
            }
            var name = "shared_file"
            try {
                contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && cursor.moveToFirst()) {
                        cursor.getString(idx)?.let { name = it }
                    }
                }
            } catch (_: Exception) {
            }
            if (!name.contains('.')) {
                val mime = contentResolver.getType(uri) ?: ""
                val ext = android.webkit.MimeTypeMap.getSingleton()
                    .getExtensionFromMimeType(mime)
                if (ext != null) name = "$name.$ext"
            }
            val dir = File(cacheDir, "incoming").apply { mkdirs() }
            val target = File(dir, name)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(target).use { output -> input.copyTo(output) }
            } ?: return null
            mapOf("path" to target.absolutePath, "name" to target.name)
        } catch (_: Exception) {
            null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperpilot/incoming")
            .setMethodCallHandler { call, result ->
                if (call.method == "getInitialFiles") {
                    val files = initialIncoming
                    initialIncoming = emptyList()
                    result.success(files)
                } else {
                    result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "paperpilot/incoming_stream")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    incomingSink = events
                }

                override fun onCancel(arguments: Any?) {
                    incomingSink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperpilot/pdf_ops")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad_args", "path is required", null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        when (call.method) {
                            "pageCount" -> {
                                val count = withRenderer(path) { it.pageCount }
                                reply(result) { it.success(count) }
                            }
                            "splitPdf" -> {
                                val outDir = call.argument<String>("outDir")!!
                                val prefix = call.argument<String>("prefix") ?: "page"
                                val outputs = splitPdf(path, outDir, prefix)
                                reply(result) { it.success(outputs) }
                            }
                            "reorderPdf" -> {
                                val outPath = call.argument<String>("outPath")!!
                                val order = call.argument<List<Int>>("order")!!
                                writePages(path, outPath, order, 2.0)
                                reply(result) { it.success(outPath) }
                            }
                            "compressPdf" -> {
                                val outPath = call.argument<String>("outPath")!!
                                val scale = call.argument<Double>("scale") ?: 1.0
                                val count = withRenderer(path) { it.pageCount }
                                writePages(path, outPath, (0 until count).toList(), scale)
                                reply(result) { it.success(outPath) }
                            }
                            else -> reply(result) { it.notImplemented() }
                        }
                    } catch (e: Exception) {
                        reply(result) { it.error("pdf_op_failed", e.message, null) }
                    }
                }.start()
            }
    }

    private fun reply(result: MethodChannel.Result, block: (MethodChannel.Result) -> Unit) {
        mainHandler.post { block(result) }
    }

    private fun <T> withRenderer(path: String, block: (PdfRenderer) -> T): T {
        val fd = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = PdfRenderer(fd)
        try {
            return block(renderer)
        } finally {
            renderer.close()
            fd.close()
        }
    }

    private fun renderPage(renderer: PdfRenderer, index: Int, scale: Double): Pair<Bitmap, Pair<Int, Int>> {
        val page = renderer.openPage(index)
        try {
            val w = (page.width * scale).toInt().coerceAtLeast(1)
            val h = (page.height * scale).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.drawColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            return Pair(bitmap, Pair(page.width, page.height))
        } finally {
            page.close()
        }
    }

    private fun writePages(input: String, output: String, order: List<Int>, scale: Double) {
        withRenderer(input) { renderer ->
            val doc = PdfDocument()
            try {
                for ((outIndex, srcIndex) in order.withIndex()) {
                    if (srcIndex < 0 || srcIndex >= renderer.pageCount) continue
                    val (bitmap, size) = renderPage(renderer, srcIndex, scale)
                    val info = PdfDocument.PageInfo.Builder(size.first, size.second, outIndex + 1).create()
                    val docPage = doc.startPage(info)
                    val canvas = docPage.canvas
                    canvas.drawColor(Color.WHITE)
                    val scaled = Bitmap.createScaledBitmap(bitmap, size.first, size.second, true)
                    canvas.drawBitmap(scaled, 0f, 0f, null)
                    doc.finishPage(docPage)
                    if (scaled !== bitmap) scaled.recycle()
                    bitmap.recycle()
                }
                val outFile = File(output)
                outFile.parentFile?.mkdirs()
                FileOutputStream(outFile).use { doc.writeTo(it) }
            } finally {
                doc.close()
            }
        }
    }

    private fun splitPdf(input: String, outDir: String, prefix: String): List<String> {
        val dir = File(outDir)
        if (!dir.exists()) dir.mkdirs()
        val outputs = mutableListOf<String>()
        val count = withRenderer(input) { it.pageCount }
        for (i in 0 until count) {
            val out = File(dir, "${prefix}_page_${i + 1}.pdf").absolutePath
            writePages(input, out, listOf(i), 2.0)
            outputs.add(out)
        }
        return outputs
    }
}
