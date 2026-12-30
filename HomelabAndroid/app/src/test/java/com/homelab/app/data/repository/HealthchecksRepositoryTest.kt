package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.HealthchecksApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HealthchecksRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(HealthchecksApi::class.java)
    private val repository = HealthchecksRepository(api, http.tls)

    @Test
    fun `listChecks maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "checks": [
                    {
                      "name": "Backup",
                      "n_pings": 42,
                      "status": "up",
                      "last_ping": "2026-01-02T03:04:05Z"
                    },
                    {
                      "name": "New"
                    }
                  ]
                }
                """.trimIndent(),
            )
            val rows = repository.listChecks("lab")
            assertEquals(42, rows.first().nPings)
            assertEquals("up", rows.first().status)
            assertNull(rows.last().lastPing)
        }

    @Test
    fun `listChecks returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""{"checks":[]}""")
            assertEquals(0, repository.listChecks("lab").size)
        }

    @Test
    fun `authentication rejects forbidden credentials`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.validateApiKey("https://lab.invalid/", "secret") }.exceptionOrNull()
            assertEquals("Healthchecks authentication failed", error?.message)
        }

    @Test
    fun `validation sends the API key to the v3 checks endpoint`() =
        runTest {
            http.enqueue("""{"checks":[]}""")
            repository.validateApiKey("https://lab.invalid/", "readonly")
            val request = http.requests.single()
            assertEquals("readonly", request.header("X-Api-Key"))
            assertEquals("/api/v3/checks/", request.url.encodedPath)
        }
}
