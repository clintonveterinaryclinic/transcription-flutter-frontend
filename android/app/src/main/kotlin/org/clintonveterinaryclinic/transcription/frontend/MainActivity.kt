package org.clintonveterinaryclinic.transcription.frontend

import android.content.ClipData
import android.content.ClipboardManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // For lib/util/rich_clipboard.dart
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.clintonveterinaryclinic.transcription.frontend/rich_clipboard",
        ).setMethodCallHandler { call, result ->
            val text = call.argument<String>("text")
            val html = call.argument<String>("html")
            if (call.method != "copy") {
                result.notImplemented()
            } else if (text == null || html == null) {
                result.error("clipboard", "Nothing to copy", null)
            } else {
                try {
                    getSystemService(ClipboardManager::class.java)
                        .setPrimaryClip(ClipData.newHtmlText("Answers", text, html))
                    result.success(null)
                } catch (e: RuntimeException) {
                    // For example if it's too large
                    result.error("clipboard", e.message, null)
                }
            }
        }
    }
}
