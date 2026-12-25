package com.jiaqifeng.hacki.widget

import android.text.Html
import android.text.format.DateUtils
import android.util.Log
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.jsoup.Jsoup
import org.jsoup.select.Selector.SelectorParseException
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.util.concurrent.Callable
import java.util.concurrent.Executors

private const val API = "https://hacker-news.firebaseio.com/v0/"
internal const val DEFAULT_STORY_SELECTOR = "#hnmain tr.athing[id]:not(.comtr)"

internal enum class StorySource(val label: String, val webPath: String? = null) {
    TOP("Top"),
    BEST("Best"),
    NEW("New"),
    ASK("Ask"),
    SHOW("Show"),
    POOL("Pool", "pool"),
    FRONT("Front", "front"),
    SHOW_NEW("New Show", "shownew"),
    ASK_NEW("New Ask", "asknew"),
    ACTIVE("Active", "active"),
    NOOB_STORIES("Noob Stories", "noobstories"),
    CLASSIC("Classic", "classic"),
    WHO_IS_HIRING("Hiring", "submitted?id=whoishiring"),
    LAUNCHES("Launches", "launches");

    val url: String
        get() = if (webPath == null) "$API${name.lowercase()}stories.json"
        else "https://news.ycombinator.com/$webPath"

    fun storyIds(data: String, selector: String = DEFAULT_STORY_SELECTOR): List<Int> {
        val ids = if (webPath == null) {
            val array = JSONArray(data)
            List(array.length()) { array.optInt(it) }
        } else {
            val page = Jsoup.parse(data)
            fun selectIds(query: String) = page.select(query).mapNotNull { it.id().toIntOrNull() }

            // The app and Jsoup can support different CSS selectors.
            val configured = try {
                if (selector.isBlank() || selector == DEFAULT_STORY_SELECTOR) emptyList() else selectIds(selector)
            } catch (_: SelectorParseException) {
                emptyList()
            }
            if (configured.any { it > 0 }) configured else selectIds(DEFAULT_STORY_SELECTOR)
        }
        return ids.filter { it > 0 }.distinct()
    }

    companion object {
        fun fromSavedName(name: String?): StorySource? =
            if (name == "JOB") WHO_IS_HIRING else entries.firstOrNull { it.name == name }
    }
}

internal val storyLimits = listOf(1, 3, 6, 10)

internal class Story private constructor(private val item: JSONObject) {
    val id = item.getInt("id")
    val title = item.getString("title").trim()
    val domain: String
        get() = runCatching { URI(item.optString("url")).host }.getOrNull().orEmpty()
    val text: String
        get() {
            val html = item.opt("text") as? String ?: return ""
            return Html.fromHtml(html, Html.FROM_HTML_MODE_COMPACT)
                .toString().replace(Regex("\\s+"), " ").trim().take(300)
        }

    fun metadata(
        age: CharSequence = DateUtils.getRelativeTimeSpanString(
            item.getLong("time") * 1000L,
            System.currentTimeMillis(),
            DateUtils.MINUTE_IN_MILLIS,
        ),
    ): String {
        val author = item.optString("by")
        val details = if (author.isEmpty()) age.toString() else "$age by $author"
        if (item.optString("type") == "job") return details
        val score = item.optInt("score", 0)
        val comments = item.optInt("descendants", 0)
        val points = if (score == 1) "pt" else "pts"
        val replies = if (comments == 1) "cmt" else "cmts"
        return "$score $points | $comments $replies | $details"
    }

    fun toJson() = JSONObject(item, arrayOf(
        "id", "title", "text", "url", "time", "by", "type", "score", "descendants",
    ))

    companion object {
        fun fromJson(item: JSONObject): Story? {
            if (item.optBoolean("dead") || item.optBoolean("deleted") ||
                item.optInt("id") <= 0 || item.optLong("time") <= 0 ||
                (item.opt("title") as? String).isNullOrBlank()
            ) return null
            return Story(item)
        }
    }
}

internal data class StorySnapshot(val stories: List<Story>, val fetchedAt: Long)

internal class StoryRepository(
    private val cacheDir: File,
    private val storySelector: String = DEFAULT_STORY_SELECTOR,
    private val fetch: (String) -> String = ::request,
) {
    fun refresh(source: StorySource, limit: Int): StorySnapshot? {
        val stories = fetchStories(source, limit)
        if (stories.size < limit) {
            val previous = cached(source, limit)
            if (previous != null && previous.stories.size > stories.size) return previous
        }
        if (stories.isEmpty()) return null

        val snapshot = StorySnapshot(stories, System.currentTimeMillis())
        val json = JSONObject()
            .put("fetchedAt", snapshot.fetchedAt)
            .put("stories", JSONArray(stories.map { it.toJson() }))
        try {
            val temporary = File.createTempFile("stories-", ".tmp", cacheDir)
            try {
                temporary.writeText(json.toString())
                if (!temporary.renameTo(file(source, limit))) throw IOException("Cache rename failed")
            } finally {
                temporary.delete()
            }
        } catch (error: IOException) {
            Log.w("StoryWidget", "Unable to cache widget stories", error)
        }
        return snapshot
    }

    // Keep each size independently so a small refresh cannot erase a larger offline list.
    fun cached(source: StorySource, limit: Int): StorySnapshot? =
        storyLimits.mapNotNull { count ->
            readData {
                val json = JSONObject(file(source, count).readText())
                val items = json.getJSONArray("stories")
                val stories = (0 until minOf(limit, items.length())).mapNotNull {
                    Story.fromJson(items.getJSONObject(it))
                }
                if (stories.isEmpty()) null else StorySnapshot(stories, json.getLong("fetchedAt"))
            }
        }.maxWithOrNull(compareBy({ it.stories.size }, { it.fetchedAt }))

    private fun file(source: StorySource, count: Int) =
        File(cacheDir, "stories-${source.name}-$count.json")

    private fun fetchStories(source: StorySource, limit: Int): List<Story> {
        val ids = readData { source.storyIds(fetch(source.url), storySelector) } ?: return emptyList()
        val stories = mutableListOf<Story>()
        val workers = Executors.newFixedThreadPool(minOf(limit, 5))
        try {
            // One extra batch can replace unavailable items without scanning the whole feed.
            for (offset in listOf(0, limit)) {
                val end = minOf(ids.size, offset + limit - stories.size)
                if (offset >= end) break
                val requests = (offset until end).map { index ->
                    val id = ids[index]
                    Callable {
                        readData {
                            Story.fromJson(JSONObject(fetch("${API}item/$id.json")))?.takeIf { it.id == id }
                        }
                    }
                }
                // invokeAll returns results in feed order regardless of network latency.
                stories += workers.invokeAll(requests).mapNotNull { it.get() }
            }
        } finally {
            workers.shutdownNow()
        }
        return stories
    }
}

private fun request(url: String): String {
    val connection = URL(url).openConnection() as HttpURLConnection
    try {
        connection.connectTimeout = 5000
        connection.readTimeout = 5000
        return connection.inputStream.bufferedReader().use { it.readText() }
    } finally {
        connection.disconnect()
    }
}

private inline fun <T> readData(block: () -> T): T? = try {
    block()
} catch (_: IOException) {
    null
} catch (_: JSONException) {
    null
}
