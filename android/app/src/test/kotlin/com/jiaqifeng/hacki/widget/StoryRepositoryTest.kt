package com.jiaqifeng.hacki.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException
import java.util.concurrent.ConcurrentLinkedQueue

class StoryRepositoryTest {
    @get:Rule val cache = TemporaryFolder()

    private fun item(id: Int, type: String = "story") = """
        {"id":$id,"time":1700000000,"type":"$type","by":"author",
         "title":"Title $id","url":"https://example.com/article",
         "score":2,"descendants":1}
    """.trimIndent()

    @Test
    fun preservesFeedOrderAndFetchesOnlyEnoughReplacements() {
        val requests = ConcurrentLinkedQueue<String>()
        val repository = StoryRepository(cache.root) { path ->
            requests.add(path)
            when (path) {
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
            when (path) {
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
            when (path) {
                "jobstories.json" -> "[1]"
                "item/1.json" -> item(1, "job")
                else -> error("Unexpected request for $path")
            }
        }

        val story = repository.refresh(StorySource.JOB, 1)!!.stories.single()
        assertEquals("now by author", story.metadata("now"))
    }

    @Test
    fun preservesFullFeedAndTimestampAcrossSmallPartialAndFailedRefreshes() {
        var feed = "[1,2,3]"
        val repository = StoryRepository(cache.root) { path ->
            if (path == "topstories.json") feed
            else item(path.substringAfter('/').substringBefore('.').toInt())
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
