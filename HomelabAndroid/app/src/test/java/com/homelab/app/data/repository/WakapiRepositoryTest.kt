package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.WakapiApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class WakapiRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(WakapiApi::class.java)
    private val repository = WakapiRepository(api, http.tls)

    @Test
    fun `missing API path falls back and caches the summary`() =
        runTest {
            http.enqueue("{}", 404)
            http.enqueue("""{"user_id":"dev","languages":[{"name":"Kotlin","total_seconds":91.5}]}""")
            val result = repository.getSummary("lab")
            assertEquals(91.5, result.languages?.single()?.totalSeconds)
            assertEquals(null, result.projects)
            assertEquals(result, repository.getSummary("lab"))
            assertEquals(
                2,
                http.requests
                    .map { it.url.encodedPath }
                    .distinct()
                    .size,
            )
            assertEquals(2, http.requests.size)
        }

    @Test
    fun `forced refresh replaces cached projects`() =
        runTest {
            http.enqueue("""{"projects":[{"name":"Home"}]}""")
            http.enqueue("""{"projects":[]}""")
            assertEquals(
                "Home",
                repository
                    .getSummary("lab")
                    .projects
                    ?.single()
                    ?.name,
            )
            repository.getSummary("lab", forceRefresh = true)
            assertEquals(0, repository.getSummary("lab").projects?.size)
        }

    @Test
    fun `unauthorized summary skips path fallback`() =
        runTest {
            http.enqueue("{}", 401)
            val error = runCatching { repository.getSummary("lab") }.exceptionOrNull()
            assertEquals(WakapiApiException.Kind.INVALID_CREDENTIALS, (error as WakapiApiException).kind)
            assertEquals(1, http.requests.size)
        }
}
