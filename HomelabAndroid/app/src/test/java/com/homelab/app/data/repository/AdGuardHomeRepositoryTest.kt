package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.AdGuardHomeApi
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException

class AdGuardHomeRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(AdGuardHomeApi::class.java)
    private val repository = AdGuardHomeRepository(api, mockk())

    @Test
    fun `getQueryLog maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "data": [
                    {
                      "question": {
                        "name": "ads.example",
                        "type": "A"
                      },
                      "client": "10.0.0.3",
                      "client_info": {
                        "name": "TV"
                      },
                      "reason": "FilteredBlackList"
                    }
                  ]
                }
                """.trimIndent(),
            )
            val rows = repository.getQueryLog("lab")
            assertEquals("ads.example", rows.single().domain)
            assertEquals("TV (10.0.0.3)", rows.single().client)
            assertTrue(rows.single().blocked)
        }

    @Test
    fun `getQueryLog returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""{"data":[]}""")
            assertEquals(0, repository.getQueryLog("lab").size)
        }

    @Test
    fun `getQueryLog handles a forbidden response`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.getQueryLog("lab") }.exceptionOrNull()
            assertEquals(403, (error as HttpException).code())
        }

    @Test
    fun `getQueryLog sends reason filters and never the removed response_status`() =
        runTest {
            http.enqueue("""{"items":[{"rule":"ads.example","status":"BLOCKED"}]}""")
            val row = repository.getQueryLog("lab", responseStatus = "blocked", offset = 12).single()
            assertEquals("ads.example", row.domain)
            assertTrue(row.blocked)
            val request = http.requests.single()
            assertEquals(
                listOf("FilteredBlackList", "FilteredBlockedService"),
                request.url.queryParameterValues("reason"),
            )
            assertEquals(null, request.url.queryParameter("response_status"))
            assertEquals("12", request.url.queryParameter("offset"))
        }

    @Test
    fun `getQueryLog surfaces a 400 instead of retrying with the removed legacy parameter`() =
        runTest {
            http.enqueue("""{"message":"unknown reason"}""", 400)
            val error = runCatching { repository.getQueryLog("lab", responseStatus = "blocked") }.exceptionOrNull()
            assertEquals(400, (error as HttpException).code())
            // No legacy retry: exactly one request went out, with reason only.
            val request = http.requests.single()
            assertEquals(null, request.url.queryParameter("response_status"))
        }

    @Test
    fun `getQueryLog does not count NotFiltered reasons as blocked`() =
        runTest {
            http.enqueue(
                """
                {
                  "data": [
                    {"question": {"name": "a.example", "type": "A"}, "client": "192.0.2.10", "reason": "NotFilteredNotFound", "status": "NOERROR"},
                    {"question": {"name": "b.example", "type": "A"}, "client": "192.0.2.10", "reason": "NotFilteredWhiteList", "status": "NOERROR"},
                    {"question": {"name": "c.example", "type": "A"}, "client": "192.0.2.10", "reason": "Rewrite", "status": "NOERROR"},
                    {"question": {"name": "d.example", "type": "A"}, "client": "192.0.2.10", "reason": "FilteredBlackList", "status": "NOERROR"},
                    {"question": {"name": "e.example", "type": "A"}, "client": "192.0.2.10", "reason": "FilteredSafeBrowsing", "status": "NOERROR"}
                  ]
                }
                """.trimIndent(),
            )
            val rows = repository.getQueryLog("lab")
            assertEquals(
                listOf(false, false, false, true, true),
                rows.map { it.blocked },
            )
        }
}
