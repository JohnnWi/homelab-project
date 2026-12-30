package com.homelab.app.data.repository

import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class MinifluxRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun profileRequiresIdentity() {
        val profile = parseMinifluxProfile(json("""{"id":7,"username":"fixture","is_admin":true,"theme":"dark"}"""))
        assertEquals(MinifluxProfile(7, "fixture", true), profile)
        assertTrue(runCatching { parseMinifluxProfile(json("""{"error_message":"invalid"}""")) }.isFailure)
    }

    @Test
    fun feedsAllowMissingAndNullCategories() {
        val feeds =
            parseMinifluxFeeds(
                json(
                    """[
            {"id":1,"title":"A","site_url":"https://a.invalid","feed_url":"https://a.invalid/rss",
             "disabled":true,"parsing_error_count":2,"category":{"id":3,"title":"Group"}},
            {"id":2,"title":"B"}, {"id":4,"title":"C","category":null}
        ]""",
                ),
            )
        val categories = parseMinifluxCategories(json("""[{"id":3,"title":"Group","hide_globally":true}]"""))
        assertEquals(categories.single(), feeds.first().category)
        assertTrue(feeds.first().disabled)
        assertEquals(2L, feeds.first().parsingErrorCount)
        assertNull(feeds[1].category)
        assertNull(feeds[2].category)
    }

    @Test
    fun countersUseIndependentSparseMaps() {
        val counts = parseMinifluxCounters(json("""{"reads":{"1":5,"3":8},"unreads":{"3":2,"4":7}}"""))
        assertEquals(13L, counts.read)
        assertEquals(9L, counts.unread)
        assertEquals(2L, counts.unreads["3"])
        assertEquals(0L, parseMinifluxCounters(json("""{"reads":{},"unreads":{}}""")).unread)
        assertTrue(runCatching { parseMinifluxCounters(json("""{"reads":{}}""")) }.isFailure)
    }

    @Test
    fun entriesKeepFeedAndTolerateInvalidDates() {
        val page =
            parseMinifluxEntries(
                json(
                    """{"total":18,"entries":[
            {"id":1,"title":"A","feed":{"id":4,"title":"Fixture"},"status":"unread","starred":true,
             "published_at":"2026-01-02T03:04:05+02:00","created_at":"2026-01-02T01:05:00Z"},
            {"id":2,"title":"B","published_at":"invalid"},
            {"id":3,"title":"C","published_at":null}
        ]}""",
                ),
            )
        assertEquals(18L, page.total)
        assertEquals(
            "Fixture",
            page.entries
                .first()
                .feed
                ?.title,
        )
        assertEquals(Instant.parse("2026-01-02T01:04:05Z"), page.entries.first().publishedAt)
        assertNull(page.entries[1].publishedAt)
        assertNull(page.entries[2].publishedAt)
    }
}
