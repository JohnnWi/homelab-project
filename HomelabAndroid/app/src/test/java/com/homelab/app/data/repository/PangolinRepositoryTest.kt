package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.PangolinApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PangolinRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(PangolinApi::class.java)
    private val repository = PangolinRepository(api, http.tls)

    @Test
    fun `listOrgs maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                {
                  "success": true,
                  "data": {
                    "orgs": [
                      {
                        "orgId": "z",
                        "name": "Zoo"
                      },
                      {
                        "orgId": "a",
                        "name": "alpha",
                        "subnet": "10.0.0.0/24"
                      }
                    ]
                  }
                }
                """.trimIndent(),
            )
            val rows = repository.listOrgs("lab")
            assertEquals(listOf("a", "z"), rows.map { it.orgId })
            assertEquals("10.0.0.0/24", rows.first().subnet)
            assertNull(rows.last().subnet)
        }

    @Test
    fun `listOrgs returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""{"data":{"orgs":[]}}""")
            assertEquals(0, repository.listOrgs("lab").size)
        }

    @Test
    fun `authentication rejects forbidden credentials`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.authenticate("https://lab.invalid/", "secret") }.exceptionOrNull()
            assertEquals("Pangolin authentication failed", error?.message)
        }

    @Test
    fun `scoped keys bypass organization discovery`() =
        runTest {
            val org = repository.listOrgs("lab", "  ops  ").single()
            assertEquals("ops", org.orgId)
            assertEquals("ops", org.name)
            assertEquals(0, http.requests.size)
        }
}
