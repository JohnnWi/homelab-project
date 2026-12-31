package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.data.remote.api.DockhandApi
import com.homelab.app.util.ServiceType
import com.sun.net.httpserver.HttpServer
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.runBlocking
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.net.InetSocketAddress
import java.security.MessageDigest
import java.util.concurrent.CopyOnWriteArrayList

class ServiceRepositoryHttpTest {
    private val http = RepositoryFixtures()
    private val context = mockk<Context>()
    private val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    private val root = "http://127.0.0.1:${server.address.port}"
    private val primary = "$root/main"
    private val backup = "$root/backup"
    private val paths = CopyOnWriteArrayList<String>()
    private val keys = CopyOnWriteArrayList<String?>()
    private val cookies = CopyOnWriteArrayList<String?>()
    private val nav = NavidromeRepository(storedService(ServiceType.NAVIDROME, primary, backup), http.tls, context)
    private val change =
        ChangeDetectionRepository(storedService(ServiceType.CHANGEDETECTION, primary, backup), http.tls, context)
    private val vik =
        VikunjaRepository(storedService(ServiceType.VIKUNJA, primary, backup), http.tls, http.json, context)

    init {
        every { context.getString(R.string.error_invalid_credentials) } returns "credentials"
        every { context.getString(R.string.error_server) } returns "server"
        every { context.getString(R.string.error_network) } returns "network"
        server.start()
    }

    @After
    fun stop() = server.stop(0)

    private fun route(
        path: String,
        status: Int = 200,
        body: String = "{}",
        cookie: String? = null,
    ) {
        server.createContext(path) { exchange ->
            exchange.use {
                paths.add(it.requestURI.toString())
                keys.add(it.requestHeaders.getFirst("x-api-key"))
                cookies.add(it.requestHeaders.getFirst("Cookie"))
                it.requestBody.readBytes()
                if (status == 0) return@use // Disconnect before sending response headers.
                if (cookie != null) it.responseHeaders.add("Set-Cookie", cookie)
                val bytes = body.encodeToByteArray()
                it.sendResponseHeaders(status, bytes.size.toLong())
                it.responseBody.write(bytes)
            }
        }
    }

    @Test
    fun dockhandRetriesLoginAndValidatesSessionCookie() =
        runBlocking {
            route("/main", 0)
            route("/backup/api/auth/login", cookie = "session=abc; HttpOnly; Path=/")
            route("/backup/api/dashboard/stats")
            val client = OkHttpClient()
            val tls = TlsClientSelector(mockk(), client, client)
            val dock = DockhandRepository(http.retrofit.create(DockhandApi::class.java), tls, mockk())
            assertEquals("session=abc", dock.authenticate(primary, "alice", "secret", "", backup))
            assertEquals("/main/api/auth/login", paths.first())
            assertEquals("/backup/api/dashboard/stats", paths.last())
            assertEquals("session=abc", cookies.last())
        }

    @Test
    fun changeDetectionRetriesWholeDashboardAfterWatchFailure() =
        runBlocking {
            route("/main/api/v1/systeminfo", body = """{"version":"old"}""")
            route("/main/api/v1/watch", 500)
            route("/backup/api/v1/systeminfo", body = """{"version":"new"}""")
            route("/backup/api/v1/watch", body = """{"a":{"url":"https://test.invalid","last_error":"timeout"}}""")
            val data = change.getDashboard("lab")
            assertEquals(backup, data.source)
            assertEquals("new", data.info.version)
            assertEquals(1, data.errorCount)
            assertEquals("https://test.invalid", data.watches.getValue("a").displayTitle)
            assertEquals(List(4) { "key" }, keys.toList())
        }

    @Test
    fun changeDetectionDistinguishesAuthServerAndTransportFailures() =
        runBlocking {
            for ((code, message) in mapOf(401 to "credentials", 404 to "network", 500 to "server")) {
                route("/$code/", code)
                val failure =
                    runCatching {
                        change.authenticate("$root/$code", "key", backup.takeIf { code == 401 }, false)
                    }
                assertEquals(message, failure.exceptionOrNull()?.message)
            }
            assertFalse(paths.any { it.startsWith("/backup") })
            route("/offline/", 0)
            assertTrue(
                runCatching { change.authenticate("$root/offline", "key", null, false) }
                    .exceptionOrNull() is IOException,
            )
        }

    @Test
    fun vikunjaRecoversFromOfflineProbeAndReadsOpenTasks() =
        runBlocking {
            http.enqueueDisconnect()
            http.enqueue("""[{"id":7,"title":"Home"}]""")
            http.enqueue("""{"version":"1.0"}""")
            http.enqueue("""[{"id":9,"title":"Buy milk"},{"id":10,"title":"Done","done":true}]""")
            val data = vik.getDashboard("lab")
            assertEquals("1.0", data.version)
            assertEquals(
                "Buy milk",
                data.tasks
                    .getValue(7L)
                    .single()
                    .task.title,
            )
            assertEquals(
                "/main/api/v1/projects",
                http.requests
                    .first()
                    .url.encodedPath,
            )
            assertTrue(http.requests.drop(1).all { it.url.encodedPath.startsWith("/backup/") })
            assertEquals(
                "/backup/api/v1/projects/7/tasks",
                http.requests
                    .last()
                    .url.encodedPath,
            )
            assertEquals(
                "done = false",
                http.requests
                    .last()
                    .url
                    .queryParameter("filter"),
            )
            assertTrue(http.requests.all { it.header("Authorization") == "Bearer key" })
        }

    @Test
    fun vikunjaMapsProbeErrorsAndStopsOnUnauthorized() =
        runBlocking {
            for ((code, message) in mapOf(401 to "credentials", 404 to "network", 500 to "server")) {
                http.enqueue("{}", code)
                val failure = runCatching { vik.authenticate(primary, "key", backup.takeIf { code == 401 }, false) }
                assertEquals(message, failure.exceptionOrNull()?.message)
            }
            assertEquals(3, http.requests.size)
        }

    private fun ok(fields: String) = """{"subsonic-response":{"status":"ok","version":"1.16.1",$fields}}"""

    @Test
    fun navidromeSignsEachRequestAndIsolatesPanelFailure() =
        runBlocking {
            route("/main/", 0)
            route("/backup/rest/ping.view", body = ok(""""type":"navidrome""""))
            route("/backup/rest/getArtists.view", body = ok(""""artists":{"index":[{"artist":[{"albumCount":4}]}]}"""))
            route("/backup/rest/getAlbumList2.view", body = ok(""""albumList2":{"album":[{"name":"Sky"}]}"""))
            route("/backup/rest/search3.view", body = ok(""""searchResult3":{"totalHits":13}"""))
            route("/backup/rest/getNowPlaying.view", 500)
            val data = nav.getDashboard("lab")
            assertEquals(NavidromeLibrary(1, 4), data.library.dataOrNull())
            assertEquals(13L, data.songs.dataOrNull())
            assertEquals(
                "Sky",
                data.recent
                    .dataOrNull()
                    ?.single()
                    ?.name,
            )
            assertEquals(NavidromePanel.Failed, data.playing)
            val urls = paths.filter { it.startsWith("/backup/") }.map { "$root$it".toHttpUrl() }
            assertEquals(5, urls.size)
            assertEquals(5, urls.map { it.queryParameter("s") }.distinct().size)
            for (url in urls) {
                assertEquals("alice", url.queryParameter("u"))
                assertFalse(url.toString().contains("secret"))
                val salt = requireNotNull(url.queryParameter("s"))
                val digest = MessageDigest.getInstance("MD5").digest("secret$salt".encodeToByteArray())
                assertEquals(
                    java.util.HexFormat
                        .of()
                        .formatHex(digest),
                    url.queryParameter("t"),
                )
            }
        }

    @Test
    fun navidromeRedactsHttpErrorsAndStopsOnSubsonicAuthFailure() =
        runBlocking {
            for (code in listOf(401, 404, 500)) {
                route("/$code/", code)
                val failure = runCatching { nav.authenticate("$root/$code", "alice", "secret", null, false) }
                assertEquals("network", failure.exceptionOrNull()?.message)
            }
            route("/main/", body = """{"subsonic-response":{"status":"failed","error":{"code":40}}}""")
            val failure = runCatching { nav.authenticate(primary, "alice", "secret", backup, false) }
            assertEquals("credentials", failure.exceptionOrNull()?.message)
            assertFalse(paths.any { it.startsWith("/backup/") })
        }
}
