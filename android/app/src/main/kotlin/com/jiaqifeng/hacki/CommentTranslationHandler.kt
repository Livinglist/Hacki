package com.jiaqifeng.hacki

import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.util.Locale

/** Translates English comment prose on device, downloading models when needed. */
internal class CommentTranslationHandler : MethodChannel.MethodCallHandler, Closeable {
    private val requests = mutableSetOf<Request>()
    private var closed = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (closed) {
            result.error("translation_cancelled", "Translation is no longer available.", null)
            return
        }

        when (call.method) {
            "isAvailable" -> result.success(true)
            "translate" -> translate(call, result)
            else -> result.notImplemented()
        }
    }

    private fun translate(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<*, *>
        val text = arguments?.get("text") as? String
        val targetTag = arguments?.get("targetLanguage") as? String
        if (text == null || targetTag == null || !LANGUAGE_TAG.matches(targetTag)) {
            result.error("invalid_arguments", "Provide text and a valid targetLanguage.", null)
            return
        }

        val locale = Locale.forLanguageTag(targetTag.replace('_', '-'))
        // ML Kit offers one Chinese model, whose output is Simplified Chinese.
        // Do not claim support for a requested Traditional Chinese writing system.
        val traditionalChinese = locale.language == "zh" && (
            locale.script.equals("Hant", ignoreCase = true) ||
                (!locale.script.equals("Hans", ignoreCase = true) &&
                    locale.country in setOf("TW", "HK", "MO"))
            )
        val target = TranslateLanguage.fromLanguageTag(locale.toLanguageTag())
        if (traditionalChinese || target == null) {
            result.error("unsupported_language", "This target language is not supported.", null)
            return
        }
        if (target == TranslateLanguage.ENGLISH || text.isBlank()) {
            result.success(text)
            return
        }

        val options = TranslatorOptions.Builder()
            .setSourceLanguage(TranslateLanguage.ENGLISH)
            .setTargetLanguage(target)
            .build()
        val translator = Translation.getClient(options)
        val request = Request(translator, result)
        requests.add(request)
        translator.downloadModelIfNeeded(DownloadConditions.Builder().build())
            .addOnSuccessListener modelReady@ {
                if (request !in requests) return@modelReady
                translator.translate(text)
                    .addOnSuccessListener { translated -> finish(request, translated) }
                    .addOnFailureListener {
                        fail(request, "translation_failed", "Could not translate this comment.")
                    }
            }
            .addOnFailureListener {
                fail(request, "model_download_failed", "Could not download the translation model.")
            }
    }

    private fun finish(request: Request, text: String) {
        if (!requests.remove(request)) return
        request.translator.close()
        request.result.success(text)
    }

    private fun fail(request: Request, code: String, message: String) {
        if (!requests.remove(request)) return
        request.translator.close()
        request.result.error(code, message, null)
    }

    override fun close() {
        if (closed) return
        closed = true
        requests.toList().forEach {
            fail(it, "translation_cancelled", "Translation was cancelled.")
        }
    }

    private class Request(val translator: Translator, val result: MethodChannel.Result)

    private companion object {
        val LANGUAGE_TAG = Regex("^[a-zA-Z]{2,3}(?:[-_][a-zA-Z0-9]{2,8})*$")
    }
}
