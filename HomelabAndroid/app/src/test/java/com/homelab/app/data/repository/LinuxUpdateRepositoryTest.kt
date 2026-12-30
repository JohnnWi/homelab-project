package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.LinuxUpdateApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LinuxUpdateRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(LinuxUpdateApi::class.java)
    private val repository = LinuxUpdateRepository(api, http.tls)

    @Test
    fun `getDashboardSystems maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "systems": [
                    {
                      "name": "db",
                      "sortOrder": "2"
                    },
                    {
                      "name": "Zoo",
                      "sortOrder": 1
                    },
                    {
                      "name": "app",
                      "sortOrder": 1,
                      "securityCount": "3"
                    }
                  ]
                }
                """.trimIndent(),
            )
            val rows = repository.getDashboardSystems("lab")
            assertEquals(listOf("app", "Zoo", "db"), rows.map { it.name })
            assertEquals(3, rows.first().securityCount)
            assertNull(rows.last().osName)
        }

    @Test
    fun `getDashboardSystems returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""{"systems":[]}""")
            assertEquals(0, repository.getDashboardSystems("lab").size)
        }

    @Test
    fun `authentication rejects forbidden credentials`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.authenticate("https://lab.invalid/", "secret") }.exceptionOrNull()
            assertEquals("Linux Update authentication failed", error?.message)
        }

    @Test
    fun `authentication normalizes an existing bearer prefix`() =
        runTest {
            http.enqueue("""{"stats":{}}""")
            repository.authenticate("https://lab.invalid/", " bearer key ")
            val request = http.requests.single()
            assertEquals("Bearer key", request.header("Authorization"))
            assertEquals("/api/dashboard/stats", request.url.encodedPath)
        }
}
