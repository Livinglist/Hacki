package com.jiaqifeng.hacki

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class HnLoginViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(null) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        HnLoginView(context, MethodChannel(messenger, "hacki/hn-login/$viewId"))
}

/** The login profile is separate from the article browser's default profile. */
private class HnLoginView(context: Context, private val channel: MethodChannel) :
    PlatformView, WebViewClient() {
    private val webView = WebView(context)
    private val cookies = loginCookieManager()
    private var pending: MethodChannel.Result? = null

    // Set the profile before the first navigation. Only a verified login
    // profile may have its cookies cleared, even on older WebView providers.
    private fun loginCookieManager(): CookieManager? {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)) return null
        return try {
            WebViewCompat.setProfile(webView, PROFILE)
            WebViewCompat.getProfile(webView).takeIf { it.name == PROFILE }?.cookieManager
        } catch (_: UnsupportedOperationException) {
            null
        } catch (_: IllegalStateException) {
            null
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when {
                call.method != "login" -> result.notImplemented()
                cookies == null -> result.error("profile_unavailable", null, null)
                pending != null -> result.error("login_pending", null, null)
                else -> {
                    pending = result
                    // Android profiles persist. Discard a session left by a previous
                    // process before accepting cookies from this login.
                    cookies.removeAllCookies {
                        if (pending == null) return@removeAllCookies
                        if (session() != null) return@removeAllCookies fail()
                        webView.webViewClient = this
                        webView.settings.javaScriptEnabled = true
                        webView.settings.domStorageEnabled = true
                        webView.loadUrl("${HOME}login")
                    }
                }
            }
        }
    }

    private fun session(): String? = cookies?.getCookie(HOME)
        ?.split(';')?.map { it.trim() }
        ?.singleOrNull { it.startsWith("user=") && it.length > 5 }

    private fun isHackerNews(uri: Uri): Boolean =
        uri.scheme == "https" && uri.encodedAuthority == HOST

    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
        request.isForMainFrame && !isHackerNews(request.url)

    override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
        // Form submissions can skip shouldOverrideUrlLoading.
        if (!isHackerNews(Uri.parse(url))) {
            view.stopLoading()
            fail()
        }
    }

    override fun onPageFinished(view: WebView, url: String) {
        if (pending == null || view.url != url || !isHackerNews(Uri.parse(url))) return
        val cookie = session() ?: return
        pending?.success(cookie)
        pending = null
    }

    override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
        if (request.isForMainFrame) fail()
    }

    private fun fail() {
        pending?.error("login_failed", null, null)
        pending = null
    }

    override fun getView(): WebView = webView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.success(null)
        pending = null
        webView.stopLoading()
        webView.destroy()
        cookies?.removeAllCookies(null)
    }

    private companion object {
        const val PROFILE = "hacki-hn-login"
        const val HOST = "news.ycombinator.com"
        const val HOME = "https://$HOST/"
    }
}
