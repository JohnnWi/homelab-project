package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.CalagopusApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CalagopusRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(CalagopusApi::class.java)
    private val repository = CalagopusRepository(api, http.tls)

    @Test
    fun `getServers maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "servers": {
                    "total": 1,
                    "data": [
                      {
                        "uuid": "aabbccdd-1234-4321-9876-123456789abc",
                        "uuid_short": "aabbccdd",
                        "name": "Survival",
                        "limits": {
                          "memory": 4096
                        }
                      }
                    ]
                  }
                }
                """.trimIndent(),
            )
            val rows = repository.getServers("lab")
            assertEquals("aabbccdd", rows.single().uuidShort)
            assertEquals(4096, rows.single().limits.memory)
            assertNull(rows.single().description)
        }

    @Test
    fun `getServers returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""{"servers":{"data":[]}}""")
            assertEquals(0, repository.getServers("lab").size)
        }

    @Test
    fun `getServers handles a forbidden response`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.getServers("lab") }.exceptionOrNull()
            assertEquals(CalagopusApiException.Kind.INVALID_CREDENTIALS, (error as CalagopusApiException).kind)
        }

    @Test
    fun `malformed server payload maps to server error`() =
        runTest {
            http.enqueue("""{"servers":""")
            val error = runCatching { repository.getServers("lab") }.exceptionOrNull()
            assertEquals(CalagopusApiException.Kind.SERVER_ERROR, (error as CalagopusApiException).kind)
        }
}
