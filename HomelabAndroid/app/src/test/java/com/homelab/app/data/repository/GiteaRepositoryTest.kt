package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.GiteaApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException

class GiteaRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(GiteaApi::class.java)
    private val repository = GiteaRepository(api, http.json)

    @Test
    fun `getUserRepos maps records with optional fields missing`() =
        runTest {
            http.enqueue("""[{"id":7,"name":"lab","owner":{"login":"ada"},"private":true,"stars_count":3}]""")
            val rows = repository.getUserRepos("lab")
            assertEquals("ada", rows.single().owner.login)
            assertTrue(rows.single().isPrivate)
            assertEquals(3, rows.single().stars_count)
            assertNull(rows.single().language)
        }

    @Test
    fun `getUserRepos returns an empty list for an empty response`() =
        runTest {
            http.enqueue("""[]""")
            assertEquals(0, repository.getUserRepos("lab").size)
        }

    @Test
    fun `getUserRepos handles a forbidden response`() =
        runTest {
            http.enqueue("""{"message":"Forbidden"}""", 403)
            val error = runCatching { repository.getUserRepos("lab") }.exceptionOrNull()
            assertEquals(403, (error as HttpException).code())
        }

    @Test
    fun `full page triggers a second request and preserves order`() =
        runTest {
            val page = (1..50).joinToString(",") { """{"id":$it,"name":"lab$it","owner":{"login":"ada"}}""" }
            http.enqueue("[$page]")
            http.enqueue("""[{"id":51,"name":"last","owner":{"login":"ada"}}]""")
            assertEquals((1..51).toList(), repository.getUserRepos("lab").map { it.id })
            assertEquals(listOf("1", "2"), http.requests.map { it.url.queryParameter("page") })
        }
}
