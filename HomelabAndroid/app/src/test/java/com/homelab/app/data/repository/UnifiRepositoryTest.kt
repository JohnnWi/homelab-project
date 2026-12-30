package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.UnifiApi
import com.homelab.app.domain.model.ServiceInstance
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import java.io.IOException
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class UnifiRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = mockk<UnifiApi>()
    private val instances = mockk<ServiceInstancesRepository>()
    private val repository = UnifiRepository(api, instances)

    init {
        val instance = mockk<ServiceInstance>()
        every { instance.url } returns "https://api.ui.com"
        every { instance.apiKey } returns "key"
        coEvery { instances.getInstance("lab") } returns instance
        coEvery { api.getJson(any(), bypass = "true", apiKey = "key") } throws IOException("timeout")
    }

    private fun sites(payload: String) {
        coEvery {
            api.getJson(match { it.contains("/v1/sites?") }, bypass = "true", apiKey = "key")
        } returns http.json.parseToJsonElement(payload)
    }

    @Test
    fun `sites combine client counts and skip missing identifiers`() =
        runTest {
            sites(
                """
                {"data":[{"siteId":"a","meta":{"desc":"Home"},
                  "statistics":{"counts":{"devices":4,"wifiClient":5,"wiredClient":3}}}, {"meta":{}}]}
                """.trimIndent(),
            )
            val site = repository.getDashboard("lab").sites.single()
            assertEquals("Home", site.name)
            assertEquals(8, site.clientCount)
            assertEquals(4, site.deviceCount)
        }

    @Test
    fun `optional endpoint failures preserve site totals`() =
        runTest {
            sites("""{"data":[{"siteId":"a","statistics":{"counts":{"devices":6}}}]}""")
            val summary = repository.getSummary("lab")
            assertEquals(6, summary.totalDevices)
            assertEquals(1, summary.sites)
        }

    @Test
    fun `empty site list yields zero totals`() =
        runTest {
            sites("""{"data":[]}""")
            val summary = repository.getSummary("lab")
            assertEquals(0, summary.sites)
            assertEquals(0, summary.totalDevices)
        }
}
