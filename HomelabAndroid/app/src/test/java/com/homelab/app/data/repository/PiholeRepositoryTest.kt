package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.PiholeApi
import io.mockk.coEvery
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import retrofit2.HttpException

class PiholeRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(PiholeApi::class.java)
    private val instances = mockk<ServiceInstancesRepository>()
    private val repository = PiholeRepository(api, instances)

    init {
        coEvery { instances.getInstance("lab") } returns null
    }

    @Test
    fun `v6 domains preserve ids and default missing kind`() =
        runTest {
            http.enqueue(
                """{"domains":[{"id":42,"domain":"ads.example","type":"deny","kind":"regex"},{"domain":"lab.test"}]}""",
            )
            val rows = repository.getDomains("lab")
            assertEquals(42, rows.first().id)
            assertEquals("deny", rows.first().list)
            assertEquals("regex", rows.first().kind)
            assertEquals("exact", rows.last().kind)
            assertEquals("lab.test", rows.last().domain)
        }

    @Test
    fun `empty domains produce no rules`() =
        runTest {
            http.enqueue("""{"domains":[]}""")
            assertEquals(0, repository.getDomains("lab").size)
        }

    @Test
    fun `unauthorized request without stored instance is not retried`() =
        runTest {
            http.enqueue("""{"error":{"key":"unauthorized"}}""", 401)
            val error = runCatching { repository.getDomains("lab") }.exceptionOrNull()
            assertEquals(401, (error as HttpException).code())
            assertEquals(1, http.requests.size)
        }
}
