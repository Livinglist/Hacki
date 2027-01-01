package com.jiaqifeng.hacki.widget

import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.TypefaceSpan
import android.widget.RemoteViews
import org.json.JSONException
import org.json.JSONObject

internal class StoryWidgetTheme(json: String?, private val night: Boolean) {
    private val palettes = try {
        json?.let { JSONObject(it) }
    } catch (_: JSONException) {
        null
    }

    enum class Color(val key: String, val light: Int, val dark: Int) {
        BACKGROUND("background", 0xfffafafa.toInt(), 0xff181818.toInt()),
        TITLE("title", 0xff1b1b1b.toInt(), 0xffeeeeee.toInt()),
        BODY("body", 0xff444444.toInt(), 0xffdddddd.toInt()),
        METADATA("metadata", 0xff606060.toInt(), 0xffaaaaaa.toInt()),
    }

    fun color(color: Color, dark: Boolean): Int {
        val fallback = if (dark) color.dark else color.light
        val palette = palettes?.optJSONObject(if (dark) "dark" else "light")
        return palette?.optLong(color.key, fallback.toLong())?.toInt() ?: fallback
    }

    fun paint(views: RemoteViews, id: Int, method: String, color: Color) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The launcher can switch appearances even when Hacki isn't running.
            views.setColorInt(id, method, color(color, false), color(color, true))
        } else {
            views.setInt(id, method, color(color, night))
        }
    }

    // RemoteViews crosses process boundaries, so use Android's matching system families.
    private val family = when (palettes?.optJSONObject("light")?.optString("font")) {
        "ubuntuMono", "courier" -> "monospace"
        "robotoSlab", "notoSerif", null -> "serif"
        else -> "sans-serif"
    }

    fun text(views: RemoteViews, id: Int, text: String, color: Color) {
        val styled = SpannableString(text)
        styled.setSpan(TypefaceSpan(family), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        views.setTextViewText(id, styled)
        paint(views, id, "setTextColor", color)
    }
}
