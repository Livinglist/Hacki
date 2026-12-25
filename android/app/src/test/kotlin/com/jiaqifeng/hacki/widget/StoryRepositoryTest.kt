package com.jiaqifeng.hacki.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException
import java.util.concurrent.ConcurrentLinkedQueue

class StoryRepositoryTest {
    private val api = "https://hacker-news.firebaseio.com/v0/"
    private val website = "https://news.ycombinator.com/"

    @get:Rule val cache = TemporaryFolder()

    private fun item(id: Int, type: String = "story") = """
        {"id":$id,"time":1700000000,"type":"$type","by":"author",
         "title":"Title $id","url":"https://example.com/article",
         "score":2,"descendants":1}
    """.trimIndent()

    @Test
    fun offersTheHomeStoryListsInTabSettingsOrder() {
        val lists = listOf(
            "Top" to "${api}topstories.json",
            "Best" to "${api}beststories.json",
            "New" to "${api}newstories.json",
            "Ask" to "${api}askstories.json",
            "Show" to "${api}showstories.json",
            "Pool" to "${website}pool",
            "Front" to "${website}front",
            "New Show" to "${website}shownew",
            "New Ask" to "${website}asknew",
            "Active" to "${website}active",
            "Noob Stories" to "${website}noobstories",
            "Classic" to "${website}classic",
            "Hiring" to "${website}submitted?id=whoishiring",
            "Launches" to "${website}launches",
        )
        assertEquals(lists, StorySource.entries.map { it.label to it.url })
        assertEquals(StorySource.WHO_IS_HIRING, StorySource.fromSavedName("JOB"))
    }

    @Test
    fun webListsKeepPageOrderSkipCommentsAndUseTheirOwnCache() {
        val page = """
            <table id="hnmain">
              <tr class="athing submission" id="21"></tr>
              <tr class="athing comtr" id="20"></tr>
              <tr class="athing" id="invalid"></tr>
              <tr class="athing" id="21"></tr>
              <tr id="19" class="athing"></tr>
              <tr class="athing submission" id="42"></tr>
            </table>
        """.trimIndent()
        val repository = StoryRepository(cache.root) { url ->
            when (url) {
                "${website}submitted?id=whoishiring" -> page
                "${api}item/21.json" -> item(21)
                "${api}item/19.json" -> "null"
                "${api}item/42.json" -> item(42)
                else -> error("Unexpected URL: $url")
            }
        }
        val snapshot = repository.refresh(StorySource.WHO_IS_HIRING, 3)!!
        assertEquals(listOf(21, 42), snapshot.stories.map { it.id })

        val offline = StoryRepository(cache.root) { "<html>Service unavailable</html>" }
        assertEquals(snapshot.fetchedAt, offline.refresh(StorySource.WHO_IS_HIRING, 3)?.fetchedAt)
        assertNull(offline.refresh(StorySource.POOL, 3))
    }

    @Test
    fun usesTheConfiguredSelectorForWebFeedsOnly() {
        val repository = StoryRepository(cache.root, "article.story") { path ->
            when (path) {
                "${website}pool" -> """<article class="story" id="23"></article>"""
                "${api}topstories.json" -> "[24]"
                "${api}item/23.json" -> item(23)
                "${api}item/24.json" -> item(24)
                else -> error("Unexpected URL: $path")
            }
        }

        assertEquals(23, repository.refresh(StorySource.POOL, 1)!!.stories.single().id)
        assertEquals(24, repository.refresh(StorySource.TOP, 1)!!.stories.single().id)
    }

    @Test
    fun usesBuiltInWebSelectorWhenTheOverrideIsUnusable() {
        val page = """
            <table id="hnmain">
                <tr class="athing" id="21"></tr>
                <tr class="athing comtr" id="20"></tr>
                <tr class="other" id="invalid"></tr>
            </table>
        """.trimIndent()
        for (selector in listOf("", "tr[", ".missing", ".other")) {
            assertEquals(selector, listOf(21), StorySource.POOL.storyIds(page, selector))
        }
    }

    @Test
    fun preservesFeedOrderAndFetchesOnlyEnoughReplacements() {
        val requests = ConcurrentLinkedQueue<String>()
        val repository = StoryRepository(cache.root) { path ->
            requests.add(path)
            when (path.removePrefix(api)) {
                "askstories.json" -> "[8,7,6,5,4,3]"
                "item/8.json" -> item(8)
                "item/7.json" -> """{"id":7,"deleted":true,"title":"Deleted","time":1}"""
                "item/6.json" -> item(6)
                "item/5.json" -> item(5)
                else -> error("Unexpected request for $path")
            }
        }

        val stories = repository.refresh(StorySource.ASK, 3)!!.stories
        assertEquals(listOf(8, 6, 5), stories.map { it.id })
        assertEquals(5, requests.size)
        assertEquals("Title 8", stories.first().title)
        assertEquals("example.com", stories.first().domain)
        assertEquals("2 pts | 1 cmt | now by author", stories.first().metadata("now"))
    }

    @Test
    fun invalidItemsDoNotTriggerMoreThanOneReplacementBatch() {
        val repository = StoryRepository(cache.root) { path ->
            when (path.removePrefix(api)) {
                "newstories.json" -> "[1,2,3,4,5,6,7]"
                "item/1.json" -> "null"
                "item/2.json" -> throw IOException()
                "item/3.json" -> """{"id":3,"time":1,"title":" "}"""
                "item/4.json" -> item(9)
                "item/5.json" -> """{"id":5,"time":1,"dead":true,"title":"Dead"}"""
                "item/6.json" -> "invalid"
                else -> error("Unexpected request for $path")
            }
        }

        assertNull(repository.refresh(StorySource.NEW, 3))
        assertNull(repository.cached(StorySource.NEW, 3))
    }

    @Test
    fun jobMetadataOmitsPointsAndComments() {
        val repository = StoryRepository(cache.root) { path ->
            when (path.removePrefix(api)) {
                "topstories.json" -> "[1]"
                "item/1.json" -> item(1, "job")
                else -> error("Unexpected request for $path")
            }
        }

        val story = repository.refresh(StorySource.TOP, 1)!!.stories.single()
        assertEquals("now by author", story.metadata("now"))
    }

    @Test
    fun preservesFullFeedAndTimestampAcrossSmallPartialAndFailedRefreshes() {
        var feed = "[1,2,3]"
        val repository = StoryRepository(cache.root) { path ->
            if (path == "${api}topstories.json") feed
            else item(path.substringAfterLast('/').substringBefore('.').toInt())
        }
        val full = repository.refresh(StorySource.TOP, 3)!!
        assertEquals(1, repository.cached(StorySource.TOP, 1)!!.stories.single().id)
        feed = "[4]"
        assertEquals(4, repository.refresh(StorySource.TOP, 1)!!.stories.single().id)
        assertEquals(3, repository.refresh(StorySource.TOP, 3)!!.stories.size)

        val offline = StoryRepository(cache.root) { throw IOException() }
        val cached = offline.refresh(StorySource.TOP, 3)!!
        assertEquals(listOf(1, 2, 3), cached.stories.map { it.id })
        assertEquals(full.fetchedAt, cached.fetchedAt)
        assertNull(offline.refresh(StorySource.BEST, 3))
    }
}
