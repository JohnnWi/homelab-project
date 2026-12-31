package com.homelab.app.data.repository

import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.data.remote.api.DockhandApi
import com.homelab.app.data.remote.api.UnifiApi
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import java.io.IOException

internal fun storedService(type: ServiceType, url: String, fallback: String? = null): ServiceInstancesRepository {
    val instance = mockk<ServiceInstance>()
    every { instance.type } returns type
    every { instance.id } returns "lab"
    every { instance.label } returns "Cinema"
    every { instance.url } returns url
    every { instance.fallbackUrl } returns fallback
    every { instance.allowSelfSigned } returns false
    every { instance.apiKey } returns "key"
    every { instance.username } returns "alice"
    every { instance.password } returns "secret"
    return mockk { coEvery { getInstance("lab") } returns instance }
}

class LargeRepositoryHttpTest {
    private val http = RepositoryFixtures()
    private val base = "https://primary.invalid"
    private val backup = "https://backup.invalid"
    private val instances = storedService(ServiceType.RADARR, base)
    private val media = MediaArrRepository(instances, TlsClientSelector(instances, http.client, http.client))
    private val dock = DockhandRepository(http.retrofit.create(DockhandApi::class.java), http.tls, instances)
    private val unifi = UnifiRepository(http.retrofit.create(UnifiApi::class.java), instances)

    @Test
    fun radarrSearchEncodesTermAndMapsLibraryState() = runBlocking {
        http.enqueue("""[{"title":"A & B","tmdbId":42,"hasFile":true,"monitored":true},{"titleSlug":"other","monitored":true},{}]""")
        val results = media.searchContent("lab", " A & B ")
        assertEquals(listOf("In Library", "Monitored"), results.map { it.status })
        assertEquals("42", results.first().requestId)
        assertEquals("https://www.themoviedb.org/movie/42", results.first().detailsUrl)
        val request = http.requests.single()
        assertEquals("/api/v3/movie/lookup", request.url.encodedPath)
        assertEquals("A & B", request.url.queryParameter("term"))
        assertEquals("lab", request.header("X-Homelab-Instance-Id"))
    }

    @Test
    fun radarrPreservesHttpStatusAndRetriesConnectionOnBackup() = runBlocking {
        for (code in listOf(401, 404, 500)) {
            http.enqueue("{}", code)
            val failure = runCatching { media.searchContent("lab", "ab") }.exceptionOrNull()
            assertEquals("$code: Fixture", failure?.message)
        }
        http.enqueueDisconnect()
        http.enqueue("{}")
        media.authenticateWithApiKey(base, ServiceType.RADARR, "key", backup)
        assertEquals(listOf("primary.invalid", "backup.invalid"), http.requests.takeLast(2).map { it.url.host })
        assertTrue(http.requests.takeLast(2).all { it.header("X-Api-Key") == "key" })
    }

    @Test
    fun dockhandLoadsContainerAndNestedLogs() = runBlocking {
        http.enqueue("""{"container":{"id":"abc","name":"worker","image":"nginx","state":"running"}}""")
        http.enqueue("""{"logs":"started"}""")
        val detail = dock.getContainerDetail("lab", "7", "abc")
        assertEquals("worker", detail.container.name)
        assertEquals("nginx", detail.container.image)
        assertEquals("started", detail.logs)
        assertEquals(listOf("/api/containers/abc", "/api/containers/abc/logs"), http.requests.map { it.url.encodedPath })
        assertTrue(http.requests.all { it.header("X-Homelab-Instance-Id") == "lab" && it.url.queryParameter("env") == "7" })
    }

    @Test
    fun dockhandPropagatesDetailErrorsButToleratesMissingLogs() = runBlocking {
        for (code in listOf(401, 404, 500)) {
            http.enqueue("{}", code)
            val failure = runCatching { dock.getContainerDetail("lab", null, "abc") }.exceptionOrNull()
            assertEquals(code, (failure as HttpException).code())
        }
        http.enqueue("""{"id":"abc","name":"worker"}""")
        http.enqueueDisconnect()
        assertEquals("", dock.getContainerDetail("lab", null, "abc").logs)
    }

    @Test
    fun unifiLocalDashboardAssociatesDevicesWithSite() = runBlocking {
        http.enqueue("""{"data":[{"id":"a","name":"Home"}]}""")
        http.enqueue("""{"data":[{"id":"ap","name":"Hall","state":"ONLINE"}]}""")
        http.enqueue("""{"data":[{"id":"phone","name":"Mobile"}]}""")
        http.enqueue("""{"data":[{"id":"lan","name":"LAN"}]}""")
        val data = unifi.getDashboard("lab")
        assertEquals("Home", data.sites.single().name)
        assertEquals("a", data.devices.single().siteId)
        assertEquals("Hall", data.devices.single().name)
        assertEquals(1, data.totalClients)
        assertEquals("LAN", data.networks.single().name)
        assertTrue(http.requests.all { it.header("X-Homelab-Instance-Id") == "lab" })
    }

    @Test
    fun unifiTriesBothLocalPathsBeforeBackup() = runBlocking {
        http.enqueueDisconnect()
        http.enqueue("{}", 404)
        http.enqueue("""{"data":[]}""")
        unifi.authenticate(base, "key", backup)
        assertEquals(listOf("primary.invalid", "primary.invalid", "backup.invalid"), http.requests.map { it.url.host })
        assertEquals(listOf("/proxy/network/integration/v1/sites", "/v1/sites"), http.requests.take(2).map { it.url.encodedPath })
        assertTrue(http.requests.all { it.header("X-API-Key") == "key" })
    }

    @Test
    fun unifiSurfacesLastLocalFailure() = runBlocking {
        for (code in listOf(401, 404, 500)) {
            repeat(2) { http.enqueue("{}", code) }
            val failure = runCatching { unifi.authenticate(base, "key") }.exceptionOrNull()
            assertEquals(code, (failure as HttpException).code())
        }
        repeat(2) { http.enqueueDisconnect() }
        assertTrue(runCatching { unifi.authenticate(base, "key") }.exceptionOrNull() is IOException)
    }

    @Test
    fun radarrAggregatesSixEndpointsIntoDashboard() = runBlocking {
        http.enqueue("""{"version":"5.0","branch":"stable"}""")
        http.enqueue("""[{"id":1,"title":"Sky","monitored":true,"hasFile":true}]""")
        http.enqueue("""{"totalRecords":12,"records":[{"title":"Rain","size":1000,"sizeleft":250}]}""")
        http.enqueue("""{"records":[{"sourceTitle":"Lake","eventType":"grabbed"}]}""")
        http.enqueue("""[{"message":"Disk full"}]""")
        http.enqueue("""[{"movie":{"title":"Night"}}]""")
        val data = media.loadSnapshot("lab")
        assertEquals("5.0", data.version)
        assertEquals("Sky", data.libraryItems.single().title)
        assertEquals("12", data.metrics.single { it.label == "Download" }.value)
        assertEquals(0.75, requireNotNull(data.downloadItems.single().progress), 0.001)
        assertEquals("Lake", data.recentHistoryItems.single().title)
        assertEquals(listOf("Disk full"), data.warnings)
        assertEquals(listOf("Night"), data.highlights)
        assertEquals(
            listOf("system/status", "movie", "queue", "history", "health", "calendar"),
            http.requests.map { it.url.encodedPath.removePrefix("/api/v3/") },
        )
    }

    private suspend fun dashboard(type: ServiceType): MediaArrSnapshot {
        val services = storedService(type, base)
        val selector = TlsClientSelector(services, http.client, http.client)
        return MediaArrRepository(services, selector).loadSnapshot("lab")
    }

    @Test
    fun prowlarrCountsIndexerFailuresSeparatelyFromHealthWarnings() = runBlocking {
        http.enqueue("""{"version":"2.0","branch":"stable"}""")
        http.enqueue("""[{"status":"DOWN"},{"status":"healthy"},{"status":"Error connecting"}]""")
        http.enqueue("""[{"description":"No clients"}]""")
        http.enqueue("[]")
        http.enqueue("""{"records":[{"title":"Fallback"},{}]}""")

        val data = dashboard(ServiceType.PROWLARR)
        assertEquals("2", data.metrics.single { it.label == "Unhealthy" }.value)
        assertEquals(listOf("No clients"), data.warnings)
        assertEquals(listOf("event: Fallback"), data.highlights)
        assertEquals("descending", http.requests.last().url.queryParameter("sortDirection"))
    }

    @Test
    fun bazarrReadsWrappedHealthAndSkipsUnnamedTasks() = runBlocking {
        http.enqueue("""{"data":{"bazarr_version":"1.5"}}""")
        http.enqueue("""{"missing":7}""")
        http.enqueue("""{"data":[{"issue":"Disk","message":"Ignored"},{"description":"Provider"}]}""")
        http.enqueue("""{"data":[{"task":"Refresh"},{},{"name":"Scan"}]}""")

        val data = dashboard(ServiceType.BAZARR)
        assertEquals("1.5", data.version)
        assertEquals("7", data.metrics.single { it.label == "Missing" }.value)
        assertEquals(listOf("Refresh", "Scan"), data.highlights)
        assertEquals(listOf("Disk", "Provider"), data.warnings)
    }

    @Test
    fun gluetunReadsNestedVpnStateAndFiltersInvalidPorts() = runBlocking {
        http.enqueue("""{"openvpn":{"status":"running"},"vpn":{"provider":"Example"}}""")
        http.enqueue("""{"ip":"192.0.2.1","location":{"country":"IT"}}""")
        http.enqueue("192.0.2.2")
        http.enqueue("""{"ports":[0,8080,-1,8443]}""")

        val metrics = dashboard(ServiceType.GLUETUN).metrics.associate { it.label to it.value }
        assertEquals("running", metrics["Status"])
        assertEquals("Example", metrics["Provider"])
        assertEquals("192.0.2.1", metrics["Public IP"])
        assertEquals("IT", metrics["Country"])
        assertEquals("8080, 8443", metrics["Forwarded Port"])
    }

    @Test
    fun lidarrMapsAlternateRecordKeysAndClampsInconsistentSizes() = runBlocking {
        http.enqueue("""{"version":"2"}""")
        http.enqueue("""[{},{"albumTitle":"Lake","artist":{"artistName":"Echo"}}]""")
        http.enqueue("""{"queueRecords":[{},{"album":{"title":"Lake"},"size":50,"sizeleft":90}]}""")
        http.enqueue("""{"results":[{"album":{"title":"Lake"},"action":"Imported"}]}""")
        http.enqueue("""[{"type":"Warning"}]""")
        http.enqueue("[]")

        val data = dashboard(ServiceType.LIDARR)
        assertEquals("Echo", data.libraryItems.single().supporting)
        assertEquals("Lake", data.downloadItems.single().title)
        assertEquals(0.0, requireNotNull(data.downloadItems.single().progress), 0.001)
        assertEquals("Imported", data.recentHistoryItems.single().subtitle)
        assertEquals(listOf("Warning"), data.warnings)
    }

    @Test
    fun lidarrUsesFirstValidQueueSizes() = runBlocking {
        http.enqueue("""{"version":"2"}""")
        http.enqueue("[]")
        http.enqueue(
            """
            {"records":[
                {"title":"Alternate","totalSize":100,"remainingSize":25},
                {"title":"Primary","size":100,"sizeleft":60,"totalSize":200,"remainingSize":0},
                {"title":"Complete","size":100,"sizeleft":-1,"sizeLeft":0},
                {"title":"Unknown","size":0,"sizeleft":0}
            ]}
            """.trimIndent(),
        )
        http.enqueue("[]")
        http.enqueue("[]")
        http.enqueue("[]")

        val items = dashboard(ServiceType.LIDARR).downloadItems.associateBy { it.title }
        assertEquals(0.75, requireNotNull(items.getValue("Alternate").progress), 0.001)
        assertEquals(0.4, requireNotNull(items.getValue("Primary").progress), 0.001)
        assertEquals(1.0, requireNotNull(items.getValue("Complete").progress), 0.001)
        assertEquals(null, items.getValue("Unknown").progress)
    }
}
