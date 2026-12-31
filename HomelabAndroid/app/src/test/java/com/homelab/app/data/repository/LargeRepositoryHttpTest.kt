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

internal fun storedService(
    type: ServiceType,
    url: String,
    fallback: String? = null,
): ServiceInstancesRepository {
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
    fun radarrSearchEncodesTermAndMapsLibraryState() =
        runBlocking {
            http.enqueue(
                """[{"title":"A & B","tmdbId":42,"hasFile":true,"monitored":true},""" +
                    """{"titleSlug":"other","monitored":true},{}]""",
            )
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
    fun radarrPreservesHttpStatusAndRetriesConnectionOnBackup() =
        runBlocking {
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
    fun dockhandLoadsContainerAndNestedLogs() =
        runBlocking {
            http.enqueue("""{"container":{"id":"abc","name":"worker","image":"nginx","state":"running"}}""")
            http.enqueue("""{"logs":"started"}""")
            val detail = dock.getContainerDetail("lab", "7", "abc")
            assertEquals("worker", detail.container.name)
            assertEquals("nginx", detail.container.image)
            assertEquals("started", detail.logs)
            assertEquals(
                listOf("/api/containers/abc", "/api/containers/abc/logs"),
                http.requests.map { it.url.encodedPath },
            )
            assertTrue(
                http.requests.all {
                    it.header("X-Homelab-Instance-Id") == "lab" && it.url.queryParameter("env") == "7"
                },
            )
        }

    @Test
    fun dockhandPropagatesDetailErrorsButToleratesMissingLogs() =
        runBlocking {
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
    fun unifiLocalDashboardAssociatesDevicesWithSite() =
        runBlocking {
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
    fun unifiTriesBothLocalPathsBeforeBackup() =
        runBlocking {
            http.enqueueDisconnect()
            http.enqueue("{}", 404)
            http.enqueue("""{"data":[]}""")
            unifi.authenticate(base, "key", backup)
            assertEquals(
                listOf("primary.invalid", "primary.invalid", "backup.invalid"),
                http.requests.map { it.url.host },
            )
            assertEquals(
                listOf("/proxy/network/integration/v1/sites", "/v1/sites"),
                http.requests.take(2).map { it.url.encodedPath },
            )
            assertTrue(http.requests.all { it.header("X-API-Key") == "key" })
        }

    @Test
    fun unifiSurfacesLastLocalFailure() =
        runBlocking {
            for (code in listOf(401, 404, 500)) {
                repeat(2) { http.enqueue("{}", code) }
                val failure = runCatching { unifi.authenticate(base, "key") }.exceptionOrNull()
                assertEquals(code, (failure as HttpException).code())
            }
            repeat(2) { http.enqueueDisconnect() }
            assertTrue(runCatching { unifi.authenticate(base, "key") }.exceptionOrNull() is IOException)
        }

    @Test
    fun radarrAggregatesSixEndpointsIntoDashboard() =
        runBlocking {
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
    fun prowlarrCountsIndexerFailuresSeparatelyFromHealthWarnings() =
        runBlocking {
            http.enqueue("""{"version":"2.0","branch":"stable"}""")
            http.enqueue("""[{"status":"DOWN"},{"status":"healthy"},{"status":"Error connecting"}]""")
            http.enqueue("""[{"description":"No clients"}]""")
            http.enqueue("[]")
            http.enqueue("""{"records":[{"title":"Fallback"},{}]}""")

            val data = dashboard(ServiceType.PROWLARR)
            assertEquals("2", data.metrics.single { it.label == "Unhealthy" }.value)
            assertEquals(listOf("No clients"), data.warnings)
            assertEquals(listOf("event: Fallback"), data.highlights)
            assertEquals(
                "descending",
                http.requests
                    .last()
                    .url
                    .queryParameter("sortDirection"),
            )
        }

    @Test
    fun bazarrReadsWrappedHealthAndSkipsUnnamedTasks() =
        runBlocking {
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
    fun gluetunReadsNestedVpnStateAndFiltersInvalidPorts() =
        runBlocking {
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
    fun lidarrMapsAlternateRecordKeysAndClampsInconsistentSizes() =
        runBlocking {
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
    fun lidarrUsesFirstValidQueueSizes() =
        runBlocking {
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

    @Test
    fun dockhandRestartPollsUntilNestedFailure() =
        kotlinx.coroutines.test.runTest {
            http.enqueue("""{"job_id":"j1"}""")
            http.enqueue("""{"status":"running"}""")
            http.enqueue("""{"result":{"status":"FAILED","error":"busy"},"message":"finished"}""")

            val result = dock.runContainerAction("lab", " 7 ", "demo", DockhandContainerAction.RESTART)
            assertEquals(DockhandActionResult(false, "busy"), result)
            assertEquals(
                listOf("/api/containers/demo/restart", "/api/jobs/j1", "/api/jobs/j1"),
                http.requests.map { it.url.encodedPath },
            )
            assertEquals(
                "7",
                http.requests
                    .first()
                    .url
                    .queryParameter("env"),
            )
        }

    @Test
    fun dockhandStartOmitsWildcardAndReturnsJobOutput() =
        runBlocking {
            http.enqueue("""{"jobId":"j2"}""")
            http.enqueue("""{"status":"completed","result":{"output":"started"}}""")

            val result = dock.runContainerAction("lab", "ALL", "demo", DockhandContainerAction.START)
            assertEquals(DockhandActionResult(true, "started"), result)
            assertEquals("POST", http.requests.first().method)
            assertEquals(
                null,
                http.requests
                    .first()
                    .url
                    .queryParameter("env"),
            )
        }

    @Test
    fun dockhandStopDistinguishesDenialFromTransportFailure() =
        runBlocking {
            http.enqueue("""{"success":false,"error":"denied"}""")
            http.enqueue("{}", 409)

            suspend fun stop() = dock.runContainerAction("lab", null, "demo", DockhandContainerAction.STOP)
            assertEquals(DockhandActionResult(false, "denied"), stop())
            val error = runCatching { stop() }.exceptionOrNull()
            assertEquals(409, (error as HttpException).code())
            assertEquals(2, http.requests.size)
        }

    @Test
    fun jellyseerrSeparatesPageCountsFromTotalAndNormalizesStatus() =
        runBlocking {
            http.enqueue("""{"version":"1","commitTag":"demo","appData":{"dbType":"sqlite"}}""")
            http.enqueue(
                """{"totalResults":60,"results":[
                {"id":1,"status":1,"media":{"title":"First"},"requestedBy":{"displayName":"Guest"}},
                {"id":2,"status":"APPROVED","media":{"name":"Second"}},
                {"id":3,"status":5,"media":{"title":"Third"}}
            ]}""",
            )

            val data = dashboard(ServiceType.JELLYSEERR)
            assertEquals(
                mapOf("Requests" to "60", "Pending" to "1", "Approved" to "1", "Available" to "1"),
                data.metrics.associate {
                    it.label to
                        it.value
                },
            )
            assertEquals(listOf("First", "Second", "Third"), data.highlights)
            assertEquals("Guest", data.jellyseerrRequests.single { it.isPending }.requestedBy)
            assertTrue(MediaArrAction.JELLYSEERR_APPROVE_PENDING in data.actions)
        }

    @Test
    fun flaresolverrUsesSessionVersionAndIgnoresBlankIds() =
        runBlocking {
            http.enqueue("""{"status":"ok","version":"old","msg":"ready"}""")
            http.enqueue("""{"version":"new","sessions":["demo"," "]}""")

            val data = dashboard(ServiceType.FLARESOLVERR)
            assertEquals("new", data.version)
            assertEquals("1", data.metrics.single { it.label == "Sessions" }.value)
            assertEquals("ready", data.metrics.single { it.label == "Message" }.value)
            assertEquals("POST", http.requests.last().method)
            assertEquals(
                "/v1",
                http.requests
                    .last()
                    .url.encodedPath,
            )
        }

    @Test
    fun unifiGuestAuthorizationEscapesIdsAndEnforcesMinimumDuration() =
        runBlocking {
            http.enqueue("{}")
            unifi.authorizeGuest("lab", "site/a", "guest", 0)

            val request = http.requests.single()
            assertTrue(request.url.encodedPath.endsWith("/sites/site%2Fa/clients/guest/actions"))
            val buffer = okio.Buffer()
            requireNotNull(request.body).writeTo(buffer)
            val payload = org.json.JSONObject(buffer.readUtf8())
            assertEquals("AUTHORIZE_GUEST_ACCESS", payload.getString("action"))
            assertEquals(1, payload.getInt("timeLimitMinutes"))
        }

    @Test
    fun sonarrMapsSeriesMetadataAndNestedEpisodeCounts() =
        runBlocking {
            http.enqueue("""{"version":"4"}""")
            http.enqueue(
                """[{"id":7,"sortTitle":"Orbit","year":2024,"network":"Demo","tvdbId":17,
                "monitored":true,"seasonCount":1,"runtime":30,"genres":["Drama"],
                "statistics":{"episodeCount":6,"episodeFileCount":6}}]""",
            )
            http.enqueue("""{"records":[]}""")
            http.enqueue("""{"records":[]}""")
            http.enqueue("[]")
            http.enqueue("[]")

            val item = dashboard(ServiceType.SONARR).libraryItems.single()
            assertEquals("series-7", item.id)
            assertEquals("Orbit", item.title)
            assertEquals("2024 • Demo", item.subtitle)
            assertEquals("https://thetvdb.com/dereferrer/series/17", item.detailsUrl)
        }

    private fun unifiDevice(
        id: String,
        siteId: String,
    ): UnifiDevice =
        UnifiDevice(
            id = id,
            siteId = siteId,
            name = id,
            model = null,
            type = "UAP",
            macAddress = null,
            ipAddress = null,
            firmware = null,
            serial = null,
            online = true,
            upgradeable = false,
            rxBps = null,
            txBps = null,
            cpuPercent = null,
            memoryPercent = null,
            temperatureCelsius = null,
            connectedClients = null,
            ports = emptyList(),
            radios = emptyList(),
            uplinkName = null,
        )

    private fun unifiClient(
        id: String,
        siteId: String,
    ): UnifiClient =
        UnifiClient(
            id = id,
            siteId = siteId,
            name = id,
            macAddress = null,
            ipAddress = null,
            type = null,
            networkName = null,
            accessPointName = null,
            signalDbm = null,
            experiencePercent = null,
            rxBytes = null,
            txBytes = null,
            rxBps = null,
            txBps = null,
            connectedSeconds = null,
            authorized = null,
        )

    @Test
    fun unifiSiteSelectionKeepsOnlyAssociatedResources() {
        val siteA = UnifiSite("a", "A", "host-a", null, null, 1, 1, null)
        val siteB = UnifiSite("b", "B", "host-b", null, null, 1, 0, null)
        val dashboard =
            UnifiDashboardData(
                authMode = UnifiAuthMode.LOCAL_NETWORK,
                sites = listOf(siteA, siteB),
                hosts =
                    listOf(
                        UnifiHost("host-a", "Host A", null, null, null, null),
                        UnifiHost("host-b", "Host B", null, null, null, null),
                    ),
                devices = listOf(unifiDevice("d1", "a"), unifiDevice("d2", "b")),
                clients = listOf(unifiClient("c1", "a")),
                networks = listOf(UnifiNetwork("n1", "a", "LAN", null, null, null)),
                ispMetrics = emptyList(),
            )
        assertTrue(dashboard.sites.size > 1)
        assertTrue(dashboard.devices.isNotEmpty())
        dashboard.sites.forEach { site ->
            val scoped = dashboard.scoped(site.id)
            assertEquals(listOf(site), scoped.sites)
            assertEquals(dashboard.devices.filter { it.siteId == site.id }, scoped.devices)
            assertEquals(dashboard.clients.filter { it.siteId == site.id }, scoped.clients)
            assertEquals(dashboard.networks.filter { it.siteId == site.id }, scoped.networks)
            assertTrue(scoped.hosts.all { it.id == site.hostId || it.model == site.hostId })
        }
        assertEquals(dashboard, dashboard.scoped(" "))
        assertTrue(dashboard.scoped("unknown").devices.isEmpty())
    }

    private fun dockDashboard(
        stats: String?,
        brokenRoutes: Set<String> = emptySet(),
    ): DockhandRepository {
        val routes =
            mapOf<String, String?>(
                "/api/environments" to """[{"id":"7","name":"Demo"}]""",
                "/api/containers" to
                    """[{"id":"a","name":"web","state":"running"},{"id":"b","name":"db","state":"exited"}]""",
                "/api/stacks" to """[{"id":"stack","name":"project","status":"running"}]""",
                "/api/images" to """[{"id":"i","name":"image"}]""",
                "/api/volumes" to """[{"id":"v","name":"volume"}]""",
                "/api/networks" to """[{"id":"n","name":"network"}]""",
                "/api/activity" to """[{"id":"event","action":"start","target":"web"}]""",
                "/api/schedules" to """[{"id":"job","name":"backup","enabled":true}]""",
                "/api/dashboard/stats" to stats,
            ).mapValues { (path, body) -> if (path in brokenRoutes) null else body }
        val routed = RepositoryFixtures(routes)
        return DockhandRepository(routed.retrofit.create(DockhandApi::class.java), routed.tls, instances)
    }

    @Test
    fun dockhandSynthesizesStatsWhenStatsEndpointFails() =
        runBlocking {
            val data = dockDashboard(null).getDashboard("lab", "7")
            assertEquals(2, data.stats.totalContainers)
            assertEquals(1, data.stats.runningContainers)
            assertEquals(1, data.stats.issueContainers)
            assertEquals(1, data.stats.stoppedContainers)
            assertEquals("project", data.stacks.single().name)
            assertEquals("start", data.activity.single().action)
            assertTrue(data.schedules.single().enabled)
            assertEquals(listOf(1, 1, 1), listOf(data.stats.images, data.stats.volumes, data.stats.networks))
        }

    @Test
    fun dockhandMergesExplicitStatsWithResourceCounts() =
        runBlocking {
            val data = dockDashboard("""{"stats":{"total_containers":"8","running":6}}""").getDashboard("lab", "7")
            assertEquals(8, data.stats.totalContainers)
            assertEquals(6, data.stats.runningContainers)
            assertEquals(1, data.stats.stacks)
            assertEquals("Demo", data.environments.single().name)
            assertTrue(data.containers.all { it.environmentId == "7" })
        }

    @Test
    fun dockhandDeclaresPartialErrorsForFailedSections() =
        runBlocking {
            val data =
                dockDashboard(null, brokenRoutes = setOf("/api/stacks", "/api/activity"))
                    .getDashboard("lab", "7")
            assertEquals(listOf("stacks", "activity"), data.partialErrors)
            assertTrue(data.stacks.isEmpty())
            assertTrue(data.activity.isEmpty())
            assertEquals(2, data.containers.size)
            assertEquals(1, data.images.size)
        }

    @Test
    fun dockhandDeclaresNoPartialErrorsWhenAllSectionsLoad() =
        runBlocking {
            val data = dockDashboard(null).getDashboard("lab", "7")
            assertTrue(data.partialErrors.isEmpty())
        }

    private suspend fun preview(
        type: ServiceType,
        fixtures: RepositoryFixtures = http,
    ): Map<String, String> {
        val services = storedService(type, base)
        val selector = TlsClientSelector(services, fixtures.client, fixtures.client)
        return MediaArrRepository(services, selector).loadCardPreview("lab").metrics.associate { it.label to it.value }
    }

    @Test
    fun arrPreviewsUsePagedTotalsAndServiceSpecificApiVersions() =
        runBlocking {
            val apiVersions =
                listOf(ServiceType.SONARR to "v3", ServiceType.RADARR to "v3", ServiceType.LIDARR to "v1")
            for ((type, version) in apiVersions) {
                val fixtures =
                    RepositoryFixtures(
                        mapOf(
                            "/api/$version/system/status" to """{"version":"4","branch":"main"}""",
                            "/api/$version/queue" to """{"totalRecords":12,"records":[{}]}""",
                            "/api/$version/health" to "[{}]",
                            "/api/$version/calendar" to "[{},{}]",
                        ),
                    )
                assertEquals(mapOf("Download" to "12", "Health" to "1", "Upcoming" to "2"), preview(type, fixtures))
            }
        }

    @Test
    fun prowlarrPreviewCombinesHealthAndIndexerIssues() =
        runBlocking {
            http.enqueue("""{"version":"2","branch":"main"}""")
            http.enqueue("""[{"status":"down"},{"status":"ok"}]""")
            http.enqueue("[{},{}]")
            http.enqueue("[{}]")
            assertEquals(mapOf("Indexers" to "2", "Apps" to "1", "Issues" to "3"), preview(ServiceType.PROWLARR))
        }

    @Test
    fun jellyseerrPreviewCountsPendingAndAvailableOnCurrentPage() =
        runBlocking {
            http.enqueue("""{"version":"1"}""")
            http.enqueue("""{"totalResults":20,"results":[{"status":"pending"},{"status":5},{"status":1}]}""")
            assertEquals(
                mapOf("Requests" to "20", "Pending" to "2", "Available" to "1"),
                preview(ServiceType.JELLYSEERR),
            )
        }

    @Test
    fun unifiSiteManagerPreservesWanPeriodContextWhenHostsFail() =
        runBlocking {
            val fixtures =
                RepositoryFixtures(
                    mapOf(
                        "/v1/sites" to """{"data":[{"siteId":"s","meta":{"desc":"Demo"}}]}""",
                        "/v1/hosts" to null,
                        "/v1/devices" to """{"data":[]}""",
                        "/ea/isp-metrics/5m" to """{"data":[{"siteId":"s","hostId":"h","periods":[
                    {"metricTime":"t1","data":{"wan":{"download_kbps":2500,"upload_kbps":750}}},
                    {"metricTime":"t2","latency":12}
                ]}]}""",
                    ),
                )
            val services = storedService(ServiceType.UNIFI_NETWORK, "https://api.ui.com")
            val repo = UnifiRepository(fixtures.retrofit.create(UnifiApi::class.java), services)
            val data = repo.getDashboard("lab").scoped("s")
            assertTrue(data.hosts.isEmpty())
            assertEquals("Demo", data.sites.single().name)
            assertEquals(listOf("t1", "t2"), data.ispMetrics.map { it.timestamp })
            val first = data.ispMetrics.first()
            assertEquals("h", first.hostId)
            assertEquals(2.5, requireNotNull(first.downloadMbps), 0.001)
            assertEquals(0.75, requireNotNull(first.uploadMbps), 0.001)
            assertEquals(12.0, requireNotNull(data.ispMetrics.last().latencyMs), 0.001)
        }

    @Test
    fun bazarrPreviewFallsBackToHealthOnlyWithoutBadges() =
        runBlocking {
            for (badges in listOf("{}", """{"wanted":4,"unknown":9}""")) {
                http.enqueue("{}")
                http.enqueue(badges)
                http.enqueue("""{"data":[{"message":"warning"}]}""")
            }
            assertEquals(mapOf("Health" to "1"), preview(ServiceType.BAZARR))
            assertEquals(mapOf("Wanted" to "4"), preview(ServiceType.BAZARR))
        }

    @Test
    fun gluetunPreviewPrefersStructuredAddressAndFiltersPorts() =
        runBlocking {
            http.enqueue("""{"openvpn":{"status":"running"},"vpn":{"provider":"Demo"}}""")
            http.enqueue("""{"ip":"192.0.2.3"}""")
            http.enqueue("192.0.2.4")
            http.enqueue("""{"ports":[0,8080]}""")
            val metrics = preview(ServiceType.GLUETUN)
            assertEquals("running", metrics["Status"])
            assertEquals("192.0.2.3", metrics["Public IP"])
            assertEquals("8080", metrics["Forwarded Port"])
        }

    @Test
    fun flaresolverrPreviewCountsActiveSessions() =
        runBlocking {
            http.enqueue("""{"status":"ok","version":"1"}""")
            http.enqueue("""{"sessions":["a","b"]}""")
            assertEquals(mapOf("Sessions" to "2", "Status" to "ok"), preview(ServiceType.FLARESOLVERR))
        }
}
