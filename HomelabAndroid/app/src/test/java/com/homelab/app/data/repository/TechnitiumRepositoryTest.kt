package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.TechnitiumApi
import com.homelab.app.domain.model.ServiceInstance
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class TechnitiumRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(TechnitiumApi::class.java)
    private val instances = mockk<ServiceInstancesRepository>()
    private val repository = TechnitiumRepository(api, instances, http.tls)

    init {
        val instance = mockk<ServiceInstance>(relaxed = true)
        every { instance.token } returns ""
        every { instance.apiKey } returns " key "
        coEvery { instances.getInstance("lab") } returns instance
    }

    @Test
    fun `overview uses saved API key and defaults absent counters`() =
        runTest {
            http.enqueue(
                """{"status":"ok","response":{"stats":{"totalQueries":135,"totalBlocked":12,""" +
                    """"totalClients":4}}}""",
            )
            assertEquals(TechnitiumOverview(135, 12, 4, 0), repository.getOverview("lab"))
            assertEquals(
                "key",
                http.requests
                    .single()
                    .url
                    .queryParameter("token"),
            )
        }

    @Test
    fun `API error prefers the outer message`() =
        runTest {
            http.enqueue("""{"status":"error","errorMessage":"Access denied","innerErrorMessage":"Details"}""")
            val error = runCatching { repository.getOverview("lab") }.exceptionOrNull()
            assertEquals("Access denied", error?.message)
        }

    @Test
    fun `expired token without credentials requires login`() =
        runTest {
            http.enqueue("""{"status":"invalid-token"}""")
            val error = runCatching { repository.getOverview("lab") }.exceptionOrNull()
            assertEquals("Technitium session expired. Please login again.", error?.message)
        }
}
