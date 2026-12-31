package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.DockmonApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import retrofit2.HttpException

class DockmonRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(DockmonApi::class.java)
    private val repository = DockmonRepository(api, http.tls)

    @Test
    fun `getHosts maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "hosts": [
                    {
                      "id": "local",
                      "name": "NAS",
                      "status": "online"
                    },
                    {
                      "host_id": "remote",
                      "ip": "10.0.0.2"
                    }
                  ]
                }
                """.trimIndent(),
            )
            val rows = repository.getHosts("lab")
            assertEquals("online", rows.first().status)
            assertEquals("remote", rows.last().name)
            assertEquals("10.0.0.2", rows.last().address)
        }

    @Test
    fun `getHosts returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""[]""")
            assertEquals(0, repository.getHosts("lab").size)
        }

    @Test
    fun `getHosts handles a forbidden response`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.getHosts("lab") }.exceptionOrNull()
            assertEquals(403, (error as HttpException).code())
        }

    @Test
    fun `authentication retries the fallback host after an outage`() =
        runTest {
            http.enqueue("""{"detail":"Unavailable"}""", 503)
            http.enqueue("[]")
            repository.authenticate("https://lan.invalid", "Bearer key", "https://wan.invalid")
            assertEquals(listOf("lan.invalid", "wan.invalid"), http.requests.map { it.url.host })
            assertEquals("Bearer key", http.requests.last().header("Authorization"))
        }
}
