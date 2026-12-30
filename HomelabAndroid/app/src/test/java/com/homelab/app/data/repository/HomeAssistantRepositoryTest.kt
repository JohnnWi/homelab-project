package com.homelab.app.data.repository

import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNull
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import org.junit.Assert.assertTrue
import org.junit.Test

class HomeAssistantRepositoryTest {
    private fun parse(raw: String) = parseHomeAssistantStates(Json.parseToJsonElement(raw).jsonArray)

    @Test
    fun `states expose domain name value and timestamp`() {
        val entity =
            parse(
                """[{"entity_id":"sensor.test","state":"21.5","last_changed":"2026-01-01T10:00:00+00:00",
                "attributes":{"friendly_name":"Test","unit_of_measurement":"°C"}}]""",
            ).single()
        assertEquals("sensor", entity.domain)
        assertEquals("Test", entity.name)
        assertEquals("21.5 °C", entity.state)
        assertEquals("2026-01-01T10:00:00+00:00", entity.changed)
    }

    @Test
    fun `missing attributes fall back and unavailable states omit the unit`() {
        val entities =
            parse(
                """[{"entity_id":"light.test","state":"on"},
                {"entity_id":"sensor.test","state":"unavailable","attributes":{"unit_of_measurement":"W"}}]""",
            )
        assertEquals("light.test", entities[0].name)
        assertNull(entities[0].changed)
        assertEquals("unavailable", entities[1].state)
    }

    @Test
    fun `malformed rows are skipped`() {
        assertEquals(0, parse("""[null, 1, {}, {"entity_id":"invalid"}, {"entity_id":".x"}, {"entity_id":"x."}]""").size)
    }

    private fun repository(status: Int): HomeAssistantRepository {
        val instances = mockk<ServiceInstancesRepository>()
        coEvery { instances.getInstance("test") } returns
            ServiceInstance(
                "test",
                ServiceType.HOME_ASSISTANT,
                "Test",
                "https://example.test/ha/",
                apiKey = "fake",
            )
        val client =
            OkHttpClient
                .Builder()
                .addInterceptor { chain ->
                    val request = chain.request()
                    assertEquals("POST", request.method)
                    assertEquals("https://example.test/ha/api/services/light/turn_on", request.url.toString())
                    assertEquals("Bearer fake", request.header("Authorization"))
                    val body = requireNotNull(request.body)
                    assertEquals("application/json", body.contentType().toString().substringBefore(';'))
                    assertEquals("""{"entity_id":"light.test"}""", Buffer().also { body.writeTo(it) }.readUtf8())
                    Response
                        .Builder()
                        .request(request)
                        .protocol(Protocol.HTTP_1_1)
                        .code(status)
                        .message("Test")
                        .body((if (status == 200) "[]" else """{"message":"Rejected"}""").toResponseBody())
                        .build()
                }.build()
        val tls = mockk<TlsClientSelector>()
        every { tls.forAllowSelfSigned(false) } returns client
        return HomeAssistantRepository(instances, tls, Json, mockk())
    }

    @Test
    fun `callService posts only the entity id to the service URL`() =
        runBlocking {
            repository(200).callService("test", "light", "turn_on", "light.test")
        }

    @Test
    fun `callService propagates HTTP errors`() =
        runBlocking {
            val error =
                runCatching {
                    repository(400).callService("test", "light", "turn_on", "light.test")
                }.exceptionOrNull()
            assertTrue(error is IllegalStateException)
            assertEquals("HTTP 400 Rejected", error?.message)
        }
}
