package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertFalse
import junit.framework.TestCase.assertNull
import junit.framework.TestCase.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Test
import java.time.LocalDate

class PaperlessRepositoryTest {
    @Test
    fun `bulk edits target one document and use the official parameters`() {
        assertEquals("documents/bulk_edit/", PAPERLESS_BULK_PATH)
        for (field in listOf("correspondent", "document_type")) {
            val params = json("""{"$field":42}""").jsonObject
            assertEquals(
                json("""{"documents":[7],"method":"set_$field","parameters":{"$field":42}}"""),
                paperlessBulkBody(7, "set_$field", params),
            )
        }
        assertEquals(json("""{"documents":[7],"method":"reprocess"}"""), paperlessBulkBody(7, "reprocess", null))
    }

    @Test(expected = IllegalArgumentException::class)
    fun `unsupported edits are rejected`() {
        paperlessBulkBody(7, "delete", null)
    }

    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `statistics accept both file type counters and skip malformed rows`() {
        val stats =
            parsePaperlessStatistics(
                json(
                    """{"documents_total":12,"documents_inbox":3,"inbox_tag":1,"character_count":5000000000,
                    "document_file_type_counts":[null,{"mime_type":"no/count"},
                    {"mime_type":"image/png","document_count":2},
                    {"mime_type":"application/pdf","mime_type_count":10}]}""",
                ),
            )
        assertEquals(12L, stats.total)
        assertEquals(3L, stats.inbox)
        assertEquals(5_000_000_000L, stats.characters)
        assertEquals(
            listOf(PaperlessFileType("application/pdf", 10), PaperlessFileType("image/png", 2)),
            stats.fileTypes,
        )
    }

    @Test
    fun `statistics allow servers without an inbox tag`() {
        val stats = parsePaperlessStatistics(json("""{"documents_total":0,"documents_inbox":null,"inbox_tag":null}"""))
        assertNull(stats.inbox)
        assertNull(stats.characters)
        assertTrue(stats.fileTypes.isEmpty())
    }

    @Test(expected = IllegalArgumentException::class)
    fun `statistics reject other servers`() {
        parsePaperlessStatistics(json("""{"status":"ok"}"""))
    }

    @Test
    fun `documents accept dates and date times and optional relations`() {
        val documents =
            parsePaperlessDocuments(
                json(
                    """{"count":3,"next":null,"previous":null,"results":[{"title":"No id"},
                    {"id":2,"title":"Invoice","created":"2024-05-02","correspondent":7,"document_type":4,"tags":[1,3]},
                    {"id":1,"title":"","created":"2024-05-01T00:00:00+02:00","correspondent":null,"document_type":null,"tags":[]}]}""",
                ),
            )
        assertEquals(
            listOf(
                PaperlessDocument(2, "Invoice", LocalDate.of(2024, 5, 2), 7, 4, listOf(1, 3)),
                PaperlessDocument(1, "—", LocalDate.of(2024, 5, 1), null, null, emptyList()),
            ),
            documents,
        )
    }

    @Test
    fun `name lists expose the total count and further pages`() {
        val first =
            parsePaperlessNames(
                json("""{"count":2,"next":"https://paperless.invalid/api/tags/?page=2","results":[{"id":1,"name":"Inbox"}]}"""),
            )
        assertEquals(2L, first.count)
        assertTrue(first.hasNext)
        assertEquals(mapOf(1L to "Inbox"), first.names)
        assertFalse(parsePaperlessNames(json("""{"count":0,"next":null,"results":[]}""")).hasNext)
    }
}
