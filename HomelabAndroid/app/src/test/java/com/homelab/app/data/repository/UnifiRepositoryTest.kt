package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.UnifiApi
import com.homelab.app.domain.model.ServiceInstance
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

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

        val local = mockk<ServiceInstance>()
        every { local.id } returns "local"
        every { local.url } returns "https://192.168.1.1"
        every { local.apiKey } returns "key"
        coEvery { instances.getInstance("local") } returns local
        coEvery { api.getJson(any(), instanceId = "local") } throws IOException("timeout")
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

    @Test
    fun `site manager section failures are declared as partial errors`() =
        runTest {
            sites("""{"data":[{"siteId":"a","statistics":{"counts":{"devices":6}}}]}""")
            val data = repository.getDashboard("lab")
            assertEquals(1, data.sites.size)
            assertEquals(
                listOf(
                    UnifiRepository.SECTION_HOSTS,
                    UnifiRepository.SECTION_DEVICES,
                    UnifiRepository.SECTION_ISP_METRICS,
                ),
                data.partialErrors,
            )
        }

    @Test
    fun `site manager single section failure is declared on its own`() =
        runTest {
            sites("""{"data":[{"siteId":"a"}]}""")
            coEvery {
                api.getJson(match { it.contains("/v1/hosts?") }, bypass = "true", apiKey = "key")
            } returns http.json.parseToJsonElement("""{"data":[]}""")
            coEvery {
                api.getJson(match { it.contains("/v1/devices?") }, bypass = "true", apiKey = "key")
            } returns http.json.parseToJsonElement("""{"data":[]}""")
            val data = repository.getDashboard("lab")
            assertEquals(listOf(UnifiRepository.SECTION_ISP_METRICS), data.partialErrors)
        }

    private fun localJson(
        suffix: String,
        payload: String,
    ) {
        coEvery {
            api.getJson(match { it.endsWith(suffix) }, instanceId = "local")
        } returns http.json.parseToJsonElement(payload)
    }

    private fun localSites() {
        localJson("/sites", """{"data":[{"id":"s1","name":"Home"}]}""")
    }

    @Test
    fun `local section failure is declared as partial error and keeps other sections`() =
        runTest {
            localSites()
            localJson(
                "/clients",
                """{"data":[{"id":"c1","name":"Phone","mac":"00:11:22:33:44:55"}]}""",
            )
            localJson("/networks", """{"data":[{"id":"n1","name":"LAN"}]}""")
            val data = repository.getDashboard("local")
            assertEquals(listOf(UnifiRepository.SECTION_DEVICES), data.partialErrors)
            assertEquals(0, data.devices.size)
            assertEquals(1, data.clients.size)
            assertEquals(1, data.networks.size)
        }

    @Test
    fun `local total section failure throws instead of showing empty data`() =
        runTest {
            localSites()
            val result = runCatching { repository.getDashboard("local") }
            assertTrue(result.isFailure)
        }
}
