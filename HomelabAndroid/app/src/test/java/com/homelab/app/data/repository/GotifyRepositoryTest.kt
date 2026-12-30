package com.homelab.app.data.repository

import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant

class GotifyRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `current user name comes from the root object`() {
        assertEquals("fixture-user", parseGotifyUsername(json("""{"id":1,"name":"fixture-user","admin":false}""")))
        assertTrue(runCatching { parseGotifyUsername(json("""{"name":null}""")) }.isFailure)
    }

    @Test
    fun `application and client models discard secrets and tolerate missing optional fields`() {
        val apps =
            parseGotifyApplications(
                json(
                    """
            [{"id":7,"name":"fixture-app","description":"fixture","defaultPriority":4,"token":"FAKE-APP-SECRET"},
             {"id":8,"name":"fixture-other","description":""}]
        """,
                ),
            )
        val clients =
            parseGotifyClients(
                json(
                    """
            [{"id":2,"name":"fixture-client","lastUsed":null,"token":"FAKE-CLIENT-SECRET"},
             {"id":3,"name":"fixture-other","lastUsed":"2025-01-02T03:04:05Z"}]
        """,
                ),
            )
        assertEquals(GotifyApplication(7, "fixture-app", "fixture", 4), apps.first())
        assertNull(apps.last().defaultPriority)
        assertEquals(GotifyClient(2, "fixture-client", null), clients.first())
        assertEquals(Instant.parse("2025-01-02T03:04:05Z"), clients.last().lastUsed)
        assertFalse(apps.toString().contains("FAKE-APP-SECRET"))
        assertFalse(clients.toString().contains("FAKE-CLIENT-SECRET"))
    }

    @Test
    fun `messages resolve applications and keep rows with invalid dates`() {
        val messages =
            parseGotifyMessages(
                json(
                    """
            {"messages":[
              {"id":3,"appid":7,"title":"fixture","message":"body","priority":5,"date":"2025-01-02T04:04:05.123+01:00"},
              {"id":2,"appid":9,"message":"second","date":"2025-01-02T03:04:05Z"},
              {"id":1,"appid":7,"message":"third","date":"invalid"}
            ],"paging":{}}
        """,
                ),
                listOf(GotifyApplication(7, "fixture-app", "", null)),
            )
        assertEquals(
            GotifyMessage(
                3,
                "fixture-app",
                "fixture",
                "body",
                5,
                Instant.parse("2025-01-02T03:04:05.123Z"),
            ),
            messages.first(),
        )
        assertEquals("9", messages[1].application)
        assertEquals(Instant.parse("2025-01-02T03:04:05Z"), messages[1].date)
        assertNull(messages[1].priority)
        assertEquals("", messages[1].title)
        assertNull(messages.last().date)
    }
}
