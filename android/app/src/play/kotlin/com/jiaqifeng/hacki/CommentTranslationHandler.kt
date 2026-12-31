package com.jiaqifeng.hacki

import com.google.mlkit.common.MlKitException
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.util.Locale

/** Keeps the channel and its active ML Kit requests scoped to one Flutter engine. */
internal fun BinaryMessenger.registerCommentTranslation(): Closeable {
    val handler = CommentTranslationHandler()
    val channel = MethodChannel(this, "hacki/translation")
    channel.setMethodCallHandler(handler)
    return Closeable {
        channel.setMethodCallHandler(null)
        handler.close()
    }
}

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
            "resetFailures" -> result.success(null)
            "translate", "translateBatch" -> translate(call, result)
            else -> result.notImplemented()
        }
    }

    private fun translate(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<*, *>
        val batch = call.method == "translateBatch"
        val rawTexts = if (batch) {
            arguments?.get("texts") as? List<*>
        } else {
            (arguments?.get("text") as? String)?.let { listOf(it) }
        }
        val targetTag = arguments?.get("targetLanguage") as? String
        if (
            rawTexts == null || rawTexts.size > MAX_BATCH_TEXTS ||
            rawTexts.any { it !is String } || targetTag == null ||
            !LANGUAGE_TAG.matches(targetTag)
        ) {
            result.error(
                "invalid_arguments",
                "Provide texts and a valid targetLanguage.",
                errorDetails("validation"),
            )
            return
        }
        val texts = rawTexts.map { it as String }
        if (batch && texts.sumOf { it.length.toLong() } > MAX_BATCH_CHARACTERS) {
            result.error(
                "invalid_arguments",
                "Translation text is too long.",
                errorDetails("validation"),
            )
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
        // ML Kit 17.0.3 does not resolve the settings tag zh-Hans itself.
        val target = if (locale.language == "zh" && locale.script == "Hans") {
            TranslateLanguage.CHINESE
        } else {
            TranslateLanguage.fromLanguageTag(locale.toLanguageTag())
        }
        if (traditionalChinese || target == null) {
            result.error(
                "unsupported_language",
                "This target language is not supported.",
                errorDetails("language"),
            )
            return
        }
        if (target == TranslateLanguage.ENGLISH || texts.all { it.isBlank() }) {
            result.success(if (batch) texts else texts.single())
            return
        }

        val translator = try {
            val options = TranslatorOptions.Builder()
                .setSourceLanguage(TranslateLanguage.ENGLISH)
                .setTargetLanguage(target)
                .build()
            Translation.getClient(options)
        } catch (error: Exception) {
            result.error(
                "translation_failed",
                "Could not translate this comment.",
                errorDetails("initialize", error),
            )
            return
        }
        val request = Request(translator, result, texts, batch)
        requests.add(request)
        request.inFlight = true
        try {
            translator.downloadModelIfNeeded(DownloadConditions.Builder().build())
                .addOnCompleteListener { task ->
                    request.inFlight = false
                    if (request.finished) {
                        release(request)
                    } else if (task.isSuccessful) {
                        translateNext(request)
                    } else {
                        failDownload(request, task.exception)
                    }
                }
        } catch (error: Exception) {
            request.inFlight = false
            failDownload(request, error)
        }
    }

    private fun translateNext(request: Request) {
        // Keep empty/whitespace pieces verbatim and avoid extra native calls for them.
        while (
            request.translations.size < request.texts.size &&
            request.texts[request.translations.size].isBlank()
        ) {
            request.translations.add(request.texts[request.translations.size])
        }
        if (request.translations.size == request.texts.size) {
            request.finished = true
            request.result.success(
                if (request.batch) request.translations else request.translations.single(),
            )
            release(request)
            return
        }
        request.inFlight = true
        try {
            request.translator.translate(request.texts[request.translations.size])
                .addOnCompleteListener { task ->
                    request.inFlight = false
                    if (request.finished) {
                        release(request)
                    } else if (task.isSuccessful) {
                        request.translations.add(task.result)
                        translateNext(request)
                    } else {
                        failTranslation(request, task.exception)
                    }
                }
        } catch (error: Exception) {
            request.inFlight = false
            failTranslation(request, error)
        }
    }

    // Dart logs these fields once per distinct failure. Never forward raw messages,
    // stack traces or input text: SDK exceptions may contain URLs or user content.
    private fun errorDetails(stage: String, error: Throwable? = null): Map<String, Any> {
        val details = mutableMapOf<String, Any>("stage" to stage)
        if (error == null) return details
        val causes = generateSequence(error) { it.cause }.take(5).toList()
        details["exception"] = causes.joinToString(">") {
            if (it is MlKitException) "MlKitException" else it.javaClass.simpleName
        }
        causes.filterIsInstance<MlKitException>().firstOrNull()?.let {
            details["mlKitCode"] = it.errorCode
        }
        if (stage == "model_download") {
            // ML Kit embeds the Android DownloadManager reason in its message.
            for (cause in causes) {
                val message = cause.message ?: continue
                DOWNLOAD_ERROR.find(message)?.groupValues?.get(1)?.toIntOrNull()?.let {
                    details["downloadCode"] = it
                }
                when {
                    message.startsWith("Download manager service is not available") ->
                        details["reason"] = "download_manager_unavailable"
                    message.startsWith("Could not unzip translate model") ->
                        details["reason"] = "unzip_failed"
                    message.startsWith("Downloaded file is not found") ->
                        details["reason"] = "file_missing"
                }
            }
        }
        return details
    }

    private fun failDownload(request: Request, error: Exception?) = fail(
        request,
        "model_download_failed",
        "Could not download the translation model.",
        errorDetails("model_download", error),
    )

    private fun failTranslation(request: Request, error: Exception?) = fail(
        request,
        "translation_failed",
        "Could not translate this comment.",
        errorDetails("translate", error),
    )

    private fun fail(
        request: Request,
        code: String,
        message: String,
        details: Map<String, Any>? = null,
    ) {
        if (request.finished) return
        request.finished = true
        request.result.error(code, message, details)
        release(request)
    }

    private fun release(request: Request) {
        // An engine can detach while model download or translation is active.
        // Reply to cancellation immediately, but keep the native client alive
        // until its pending Task completes. The late callback then only closes it.
        if (request.inFlight || !requests.remove(request)) return
        request.translator.close()
    }

    override fun close() {
        if (closed) return
        closed = true
        requests.toList().forEach {
            fail(it, "translation_cancelled", "Translation was cancelled.")
        }
    }

    private class Request(
        val translator: Translator,
        val result: MethodChannel.Result,
        val texts: List<String>,
        val batch: Boolean,
    ) {
        val translations = mutableListOf<String>()
        var inFlight = false
        var finished = false
    }

    private companion object {
        const val MAX_BATCH_TEXTS = 32
        const val MAX_BATCH_CHARACTERS = 16000L
        val DOWNLOAD_ERROR = Regex(
            """(?:Downloading error |Model downloading failed due to error code: )(\d+)""",
        )
        val LANGUAGE_TAG = Regex("^[a-zA-Z]{2,3}(?:[-_][a-zA-Z0-9]{2,8})*$")
    }
}
