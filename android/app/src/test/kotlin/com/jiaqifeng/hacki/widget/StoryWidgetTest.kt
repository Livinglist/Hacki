package com.jiaqifeng.hacki.widget

import com.jiaqifeng.hacki.widget.StoryWidgetTheme.Color
import org.junit.Assert.assertEquals
import org.junit.Test

class StoryWidgetTest {
    @Test
    fun usesSingleStoryForNarrowWidgetsAndMoreRowsAsHeightIncreases() {
        val narrow = StoryLayout.forSize(140, 300)
        val wide = StoryLayout.forSize(250, 110)
        val large = StoryLayout.forSize(300, 300)
        assertEquals(1, narrow.count)
        assertEquals(1, StoryLayout.forSize(300, 90).count)
        assertEquals(3, wide.count)
        assertEquals(6, large.count)
        assertEquals(10, StoryLayout.forSize(320, 520).count)
        assertEquals(6, WidgetSize(large, wide).count)
        assertEquals(3, WidgetSize(narrow, wide).count)
        assertEquals(2, StoryLayout.forSize(110, 110).lines)
        assertEquals(3, StoryLayout.forSize(145, 145).lines)
        assertEquals(1, large.lines)
        assertEquals(2, StoryLayout.forSize(300, 380).lines)
    }

    @Test
    fun readsBothPalettesAndPreservesUnsignedFlutterColors() {
        val theme = StoryWidgetTheme(
            """{"light":{"background":4294967295,"metadata":2164260863},
                "dark":{"background":4278190080,"metadata":4286611584}}""",
            night = false,
        )
        assertEquals(0xffffffff.toInt(), theme.color(Color.BACKGROUND, false))
        assertEquals(0x80ffffff.toInt(), theme.color(Color.METADATA, false))
        assertEquals(0xff000000.toInt(), theme.color(Color.BACKGROUND, true))
        assertEquals(0xff808080.toInt(), theme.color(Color.METADATA, true))
    }

    @Test
    fun usesReadableDefaultsBeforeTheAppHasSentATheme() {
        for (json in listOf(null, "invalid", "{}")) {
            val theme = StoryWidgetTheme(json, night = false)
            assertEquals(Color.TITLE.light, theme.color(Color.TITLE, false))
            assertEquals(Color.TITLE.dark, theme.color(Color.TITLE, true))
        }
    }
}
