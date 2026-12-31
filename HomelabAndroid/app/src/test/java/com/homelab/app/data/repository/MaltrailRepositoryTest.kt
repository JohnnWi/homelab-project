package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.MaltrailApi
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MaltrailRepositoryTest {
    private val http = RepositoryFixtures()
    private val repo = MaltrailRepository(http.retrofit.create(MaltrailApi::class.java), http.tls)
    private val day = "2024-01-02"

    @Test
    fun emptyEventListsDoNotCreateRawFindings() =
        runBlocking {
            for (body in listOf("[]", """{"events":[]}""", """{"data":{"results":[]}}""")) {
                http.enqueue(body)
                assertTrue(body, repo.getEvents("lab", day).isEmpty())
            }
        }

    @Test
    fun dashboardReadsNestedAliasesAndIgnoresInvalidCountKeys() =
        runBlocking {
            http.enqueue("""{"counts":{"2024-01-01":2,"2024-01-02":"5","other":10}}""")
            http.enqueue(
                """{"data":{"events":[{"uid":"sample","src":"from.invalid","dst":"to.invalid",""" +
                    """"level":"low","ioc":"demo","message":"note"}]}}""",
            )
            val data = repo.getDashboard("lab", day)
            assertEquals(listOf(5, 2), data.counts.map { it.count })
            val event = data.events.single()
            assertEquals("sample", event.id)
            assertEquals("from.invalid", event.source)
            assertEquals("to.invalid", event.destination)
            assertEquals("low", event.severity)
            assertEquals("demo", event.trail)
            assertEquals("note", event.info)
        }

    @Test
    fun textEventsPreserveQuotedFieldsAndShortLines() =
        runBlocking {
            http.enqueue(
                """
                2024-01-02 12:00:00 sensor src 1 dst 2 TCP DNS demo "malware sample"
                short line
                """.trimIndent(),
            )
            val events = repo.getEvents("lab", day)
            assertEquals("2024-01-02 12:00:00", events.first().timestamp)
            assertEquals("malware sample", events.first().info)
            assertEquals("high", events.first().severity)
            assertEquals("short line", events.last().rawFields["raw"])
        }

    @Test
    fun summaryUsesLatestTimestampAndSumsAllDays() =
        runBlocking {
            http.enqueue("""{"results":{"1704067200":3,"1704153600":7}}""")
            val summary = repo.getSummary("lab")
            assertEquals(7, summary.latestCount)
            assertEquals(10, summary.totalFindings)
        }
}
