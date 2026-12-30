package com.homelab.app.data.repository

import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant

class LinkdingRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `profile accepts identity and preferences-only responses`() {
        assertEquals(LinkdingProfile(3L, "fixture"), parseLinkdingProfile(json("""{"id":3,"username":"fixture"}""")))
        assertNull(parseLinkdingProfile(json("""{"theme":"auto"}""")).username)
        assertTrue(runCatching { parseLinkdingProfile(json("{}")) }.isFailure)
    }

    @Test
    fun `bookmark titles fall back and invalid dates stay local to the row`() {
        val page =
            parseLinkdingBookmarks(
                json(
                    """
            {"count":42,"next":null,"previous":null,"results":[
                {"id":1,"url":"https://one.invalid","title":"Title","website_title":"Other",
                 "is_archived":true,"unread":true,"shared":true,"tag_names":["a","b"],
                 "date_added":"2020-09-26T09:46:23.006313Z"},
                {"id":2,"url":"https://two.invalid","title":" ","website_title":"Site","date_added":"bad"},
                {"id":3,"url":"https://three.invalid","title":"","website_title":null}
            ]}
        """,
                ),
            )
        assertEquals(42L, page.count)
        assertEquals(listOf("Title", "Site", "https://three.invalid"), page.results.map { it.title })
        val first = page.results.first()
        assertTrue(first.archived && first.unread && first.shared)
        assertEquals(listOf("a", "b"), first.tags)
        assertEquals(Instant.parse("2020-09-26T09:46:23.006313Z"), first.added)
        assertNull(page.results[1].added)
    }

    @Test
    fun `archive only needs count and tags respect the page limit`() {
        assertEquals(12L, parseLinkdingCount(json("""{"count":12}""")))
        val rows = (1..101).joinToString(",") { """{"id":$it,"name":"tag-$it","date_added":null}""" }
        val tags = parseLinkdingTags(json("""{"count":101,"results":[$rows]}"""))
        assertEquals(101L, tags.count)
        assertEquals(100, tags.results.size)
        assertEquals("tag-100", tags.results.last().name)
        assertTrue(runCatching { parseLinkdingTags(json("""{"count":1}""")) }.isFailure)
    }
}
