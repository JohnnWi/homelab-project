package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.PlexApi
import io.mockk.coEvery
import io.mockk.mockk
import java.io.IOException
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Test

class PlexRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = mockk<PlexApi>()
    private val repository = PlexRepository(api, http.tls)

    private fun container(fields: String) =
        http.json.parseToJsonElement("""{"MediaContainer":{$fields}}""").jsonObject

    init {
        val empty = container(""""Metadata":[]""")
        coEvery { api.getServerInfo(instanceId = "lab") } returns container(""""friendlyName":"Home"""")
        coEvery { api.getLibraries(instanceId = "lab") } returns
            container(""""Directory":[{"key":"7","type":"show","title":"TV"}]""")
        coEvery { api.getActiveSessions(instanceId = "lab") } returns empty
        coEvery { api.getRecentlyAdded(instanceId = "lab") } returns empty
        coEvery { api.getWatchHistory(instanceId = "lab") } returns empty
    }

    @Test
    fun `shows and episodes are counted separately`() =
        runTest {
            coEvery { api.getLibrarySize("7", instanceId = "lab") } returns container(""""totalSize":3""")
            coEvery { api.getLibrarySize("7", type = 4, instanceId = "lab") } returns container(""""size":27""")
            val data = repository.getDashboard("lab")
            assertEquals("Home", data.serverInfo.name)
            assertEquals("Unknown", data.serverInfo.platform)
            assertEquals(3, data.stats.totalItems)
            assertEquals(3, data.stats.totalShows)
            assertEquals(27, data.stats.totalEpisodes)
        }

    @Test
    fun `size failure keeps library metadata`() =
        runTest {
            coEvery { api.getLibrarySize("7", instanceId = "lab") } throws IOException("timeout")
            val data = repository.getDashboard("lab")
            assertEquals("TV", data.libraries.single().title)
            assertEquals(0, data.stats.totalItems)
            assertEquals(0, data.activeSessions.size)
        }

    @Test
    fun `empty directory needs no size requests`() =
        runTest {
            coEvery { api.getLibraries(instanceId = "lab") } returns container(""""Directory":[]""")
            val data = repository.getDashboard("lab")
            assertEquals(0, data.libraries.size)
            assertEquals(0, data.stats.totalEpisodes)
        }
}
