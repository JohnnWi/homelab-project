package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.UptimeKumaApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import retrofit2.HttpException

class UptimeKumaRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(UptimeKumaApi::class.java)
    private val repository = UptimeKumaRepository(api, http.tls)

    @Test
    fun `metrics merge by id and sort failures first`() =
        runTest {
            http.enqueue(
                """
                # TYPE monitor_status gauge
                monitor_status{monitor_id="1",monitor_name="Web"} 1
                monitor_response_time{monitor_id="1",monitor_name="Web"} 23.5
                monitor_status{monitor_id="2",monitor_name="Web"} 0
                """.trimIndent(),
            )
            val data = repository.getDashboard("lab")
            assertEquals(1, data.upCount)
            assertEquals(listOf("2", "1"), data.monitors.map { it.id })
            assertEquals(23.5, data.monitors.last().responseTimeMs)
            assertEquals(null, data.monitors.first().responseTimeMs)
        }

    @Test
    fun `malformed and unrelated samples are ignored`() =
        runTest {
            http.enqueue("process_cpu_seconds_total 12\nmonitor_status 1\nbroken")
            assertEquals(UptimeKumaSummary(0, 0), repository.getSummary("lab"))
        }

    @Test
    fun `metrics endpoint rejects invalid credentials`() =
        runTest {
            http.enqueue("Unauthorized", 401)
            val error = runCatching { repository.getSummary("lab") }.exceptionOrNull()
            assertEquals(401, (error as HttpException).code())
        }
}
