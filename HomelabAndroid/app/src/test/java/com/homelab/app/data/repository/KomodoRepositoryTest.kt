package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.KomodoApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import retrofit2.HttpException

class KomodoRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(KomodoApi::class.java)
    private val repository = KomodoRepository(api, http.tls)

    @Test
    fun `getStacks maps records with optional fields missing`() =
        runTest {
            http.enqueue(
                """
                [
                  {
                    "id": "1",
                    "name": "media",
                    "info": {
                      "state": "Running",
                      "server": "nas"
                    }
                  },
                  {},
                  {
                    "name": "backup"
                  }
                ]
                """.trimIndent(),
            )
            val rows = repository.getStacks("lab")
            assertEquals(listOf("1", "backup"), rows.map { it.id })
            assertEquals("Running", rows.first().status)
            assertEquals("nas", rows.first().server)
            assertEquals("Unknown", rows.last().status)
        }

    @Test
    fun `getStacks returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""[]""")
            assertEquals(0, repository.getStacks("lab").size)
        }

    @Test
    fun `getStacks handles a forbidden response`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.getStacks("lab") }.exceptionOrNull()
            assertEquals(403, (error as HttpException).code())
        }

    @Test
    fun `version probe maps an invalid secret to a credential error`() =
        runTest {
            http.enqueue("""{"error":"Unauthorized"}""", 401)
            val error =
                runCatching {
                    repository.authenticate("https://lab.invalid", "key", " secret ")
                }.exceptionOrNull()
            assertEquals("Invalid Komodo API credentials.", error?.message)
            assertEquals("secret", http.requests.single().header("X-Api-Secret"))
        }
}
