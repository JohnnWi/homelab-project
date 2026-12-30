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
    private val repository = AdGuardHomeRepository(api, http.retrofit, mockk())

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
    fun `unsupported reason filters retry with legacy status`() =
        runTest {
            http.enqueue("""{"message":"unknown reason"}""", 400)
            http.enqueue("""{"items":[{"rule":"fallback.example","status":"BLOCKED"}]}""")
            val row = repository.getQueryLog("lab", responseStatus = "blocked", offset = 12).single()
            assertEquals("fallback.example", row.domain)
            assertTrue(row.blocked)
            val reasons = http.requests.first().url.queryParameterValues("reason")
            assertEquals(listOf("FilteredBlackList", "FilteredBlockedService"), reasons)
            assertEquals("blocked", http.requests.last().url.queryParameter("response_status"))
            assertEquals("12", http.requests.last().url.queryParameter("offset"))
        }
}
