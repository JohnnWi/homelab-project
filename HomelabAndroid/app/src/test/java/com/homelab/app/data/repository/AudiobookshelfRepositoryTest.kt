package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNull
import junit.framework.TestCase.assertTrue
import kotlinx.serialization.json.Json
import org.junit.Test

class AudiobookshelfRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `authorization and library metadata use nested fields`() {
        assertEquals("fixture", parseShelfUsername(json("""{"user":{"username":"fixture"},"serverSettings":{}}""")))
        val libraries =
            parseShelfLibraries(
                json(
                    """{"libraries":[
            {"id":"a","name":"A","mediaType":"book"},
            {"id":"b","name":"B","mediaType":"podcast"}
        ]}""",
                ),
            )
        assertEquals(listOf(ShelfLibrary("a", "A", "book"), ShelfLibrary("b", "B", "podcast")), libraries)
        assertNull(shelfTotal(libraries))
        assertEquals(6L, shelfTotal(libraries.map { it.copy(count = 3L) }))
        assertEquals(0L, shelfTotal(emptyList()))
    }

    @Test
    fun `totals and recent results parse independently`() {
        val page =
            json(
                """{"total":42,"results":[
            {"addedAt":1234567890123,"media":{"metadata":{"title":"First"},"duration":null}}
        ]}""",
            )
        assertEquals(42L, parseShelfCount(page))
        assertEquals(listOf(ShelfItem("First", "A", 1234567890123L)), parseShelfItems(page, "A"))
        assertNull(parseShelfCount(json("""{"total":null}""")))
        assertTrue(runCatching { parseShelfItems(json("""{"results":null}"""), "A") }.isFailure)
    }

    @Test
    fun `recent items are globally ordered and capped`() {
        val items = (1L..12L).map { ShelfItem("Item", if (it % 2 == 0L) "A" else "B", it) }
        assertEquals(items.reversed().take(10), recentShelfItems(items))
    }

    @Test
    fun `zero progress counts as unfinished and missing flags are rejected`() {
        assertEquals(
            2,
            parseShelfProgress(
                json(
                    """{"mediaProgress":[
            {"progress":0,"isFinished":false},{"progress":0.5,"isFinished":false},{"progress":1,"isFinished":true}
        ]}""",
                ),
            ),
        )
        assertTrue(runCatching { parseShelfProgress(json("""{"mediaProgress":[{}]}""")) }.isFailure)
    }
}
