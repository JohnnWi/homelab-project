package com.homelab.app.data.repository

import com.homelab.app.domain.model.BackupServiceEntry
import com.homelab.app.domain.model.toBackupEntry
import com.homelab.app.domain.model.toServiceInstance
import com.homelab.app.util.ServiceType
import com.sun.net.httpserver.HttpServer
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException
import java.net.InetSocketAddress
import java.util.concurrent.atomic.AtomicInteger

class ChangeDetectionRepositoryTest {
    @Test
    fun heterogeneousErrorsAndBrokenEntries() {
        val watches =
            parseChangeDetectionWatches(
                """
                {
                  "a":{"url":"https://a.invalid","title":"","last_error":false,"last_checked":123,"unknown":3},
                  "broken":{"paused":"bad"},
                  "b":{"url":"https://b.invalid","title":"B","paused":true,"last_error":"timeout","last_changed":456},
                  "c":{"url":"https://c.invalid","last_checked":null,"muted":true,"tags":["tag"]},
                  "d":{"url":"https://d.invalid","last_error":null},
                  "e":{"url":"https://e.invalid","last_error":true},
                  "f":{"url":"https://f.invalid","last_error":"  "},
                  "missing":null
                }
                """.trimIndent(),
            )
        assertEquals(6, watches.size)
        assertEquals(setOf("b"), watches.filterValues { it.hasError }.keys)
        assertEquals("https://a.invalid", watches.getValue("a").displayTitle)
        assertEquals(123L, watches.getValue("a").lastChecked)
        assertEquals("B", watches.getValue("b").displayTitle)
        assertTrue(watches.getValue("b").paused)
        assertEquals(456L, watches.getValue("b").lastChanged)
        assertTrue(watches.getValue("c").muted)
        assertEquals(listOf("tag"), watches.getValue("c").tags)
        assertTrue(parseChangeDetectionWatches("{}").isEmpty())
    }

    @Test
    fun credentialsSurviveBackup() {
        val entry =
            BackupServiceEntry(
                type = "changedetection",
                label = "ChangeDetection",
                url = "https://primary.invalid/prefix",
                apiKey = "test-key",
                fallbackUrl = "https://fallback.invalid/prefix",
                allowSelfSigned = true,
                isPreferred = true,
            )
        val instance = requireNotNull(Json.decodeFromString<BackupServiceEntry>(Json.encodeToString(entry)).toServiceInstance())
        assertEquals(ServiceType.CHANGEDETECTION, instance.type)
        assertEquals(ServiceType.CHANGEDETECTION, ServiceType.fromStoredName("changedetection"))
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun writesAreNeverReplayedOnRetryAfterZero() {
        val calls = AtomicInteger()
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            calls.incrementAndGet()
            exchange.responseHeaders.add("Retry-After", "0")
            exchange.sendResponseHeaders(503, -1)
            exchange.close()
        }
        server.start()
        try {
            val url = "http://127.0.0.1:${server.address.port}/api/v1/watch/a"
            val client = OkHttpClient()
            listOf(
                Request.Builder().url("$url?recheck=1").build(),
                Request
                    .Builder()
                    .url(url)
                    .put("""{"paused":true}""".toRequestBody())
                    .build(),
            ).forEachIndexed { index, request ->
                try {
                    client
                        .singleChangeDetectionWrite()
                        .newCall(request)
                        .execute()
                        .use { assertEquals(503, it.code) }
                } catch (_: IOException) {
                    // The single-send guard rejected the automatic follow-up.
                }
                assertEquals(index + 1, calls.get())
            }
        } finally {
            server.stop(0)
        }
    }
}
