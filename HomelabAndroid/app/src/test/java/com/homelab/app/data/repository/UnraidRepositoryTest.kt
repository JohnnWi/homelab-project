package com.homelab.app.data.repository

import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class UnraidRepositoryTest {
    @Test
    fun parsesWorkloadsAndParity() {
        val container =
            Json.decodeFromString<UnraidContainer>(
                """{"id":"docker:1","state":"RUNNING","status":"Up (Paused)"}""",
            )
        val vm = Json.decodeFromString<UnraidVm>("""{"id":"vm:2","name":"Test","state":"SHUTOFF"}""")
        val array =
            Json.decodeFromString<UnraidArray>(
                """{"state":"STARTED","capacity":null,"parityCheckStatus":{
                "status":"PAUSED","progress":42,"errors":0,"running":true,"paused":true}}""",
            )
        assertEquals("docker:1", container.id)
        assertEquals("vm:2", vm.id)
        assertEquals(UnraidParityCheck("PAUSED", 42, 0, true, true), array.parityCheckStatus)
    }

    private fun repository(reply: (JsonObject) -> String): UnraidRepository {
        val instance =
            mockk<ServiceInstance> {
                every { type } returns ServiceType.UNRAID
                every { url } returns "https://example.invalid"
                every { fallbackUrl } returns null
                every { apiKey } returns "fixture"
                every { allowSelfSigned } returns false
            }
        val instances = mockk<ServiceInstancesRepository>()
        coEvery { instances.getInstance("test") } returns instance
        val client =
            OkHttpClient
                .Builder()
                .addInterceptor { chain ->
                    val request = chain.request()
                    assertEquals("/graphql", request.url.encodedPath)
                    assertEquals("fixture", request.header("x-api-key"))
                    val buffer = Buffer()
                    checkNotNull(request.body).writeTo(buffer)
                    val body = reply(Json.parseToJsonElement(buffer.readUtf8()).jsonObject)
                    Response
                        .Builder()
                        .request(request)
                        .protocol(Protocol.HTTP_1_1)
                        .code(200)
                        .message("OK")
                        .body(body.toResponseBody())
                        .build()
                }.build()
        val tls = mockk<TlsClientSelector>()
        every { tls.forAllowSelfSigned(false) } returns client
        return UnraidRepository(instances, tls, Json, mockk())
    }

    @Test
    fun restartStopsBeforeStarting() =
        runTest {
            val actions = mutableListOf<String>()
            val repository =
                repository { payload ->
                    assertEquals(JsonPrimitive("docker:1"), payload.getValue("variables").jsonObject["id"])
                    val query = payload.getValue("query").jsonPrimitive.content
                    val action = if ("stop(id:" in query) "stop" else "start"
                    assertTrue("$action(id:" in query)
                    actions.add(action)
                    """{"data":{"docker":{"$action":{"id":"docker:1"}}}}"""
                }
            repository.containerAction("test", "docker:1", "restart")
            assertEquals(listOf("stop", "start"), actions)
        }

    @Test
    fun partialErrorAbortsRestart() =
        runTest {
            var requests = 0
            val repository =
                repository {
                    requests++
                    """{"data":{"docker":{"stop":{"id":"docker:1"}}},"errors":[{"message":"Failed stop"}]}"""
                }
            val result = runCatching { repository.containerAction("test", "docker:1", "restart") }
            assertEquals("Failed stop", result.exceptionOrNull()?.message)
            assertEquals(1, requests)
        }

    @Test
    fun parityStartIsNonCorrecting() =
        runTest {
            repository { payload ->
                assertEquals(JsonPrimitive(false), payload.getValue("variables").jsonObject["correct"])
                """{"data":{"parityCheck":{"start":false}}}"""
            }.parityAction("test", "start")
        }
}
