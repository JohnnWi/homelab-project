package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.PatchmonApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class PatchmonRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(PatchmonApi::class.java)
    private val repository = PatchmonRepository(api, http.tls)

    @Test
    fun `hosts retry rate limiting and trim the group`() =
        runTest {
            http.enqueue("{}", 429)
            http.enqueue("""{"hosts":[{"id":"h1","friendly_name":"NAS"}],"total":1,"filtered_by_groups":["Home"]}""")
            val result = repository.getHosts("lab", " Home ")
            assertEquals("NAS", result.hosts.single().friendlyName)
            assertEquals(emptyList<Any>(), result.hosts.single().hostGroups)
            assertEquals(listOf("Home"), result.filteredByGroups)
            assertEquals(listOf("Home", "Home"), http.requests.map { it.url.queryParameter("hostgroup") })
        }

    @Test
    fun `blank group omits the filter`() =
        runTest {
            http.enqueue("""{"hosts":[],"total":0}""")
            assertEquals(0, repository.getHosts("lab", " ").hosts.size)
            assertEquals(
                null,
                http.requests
                    .single()
                    .url
                    .queryParameter("hostgroup"),
            )
        }

    @Test
    fun `invalid host id is distinguished from other bad requests`() =
        runTest {
            http.enqueue("""{"error":"Invalid host ID format"}""", 400)
            val error = runCatching { repository.getHostInfo("lab", "bad") }.exceptionOrNull()
            assertEquals(PatchmonApiException.Kind.INVALID_HOST_ID, (error as PatchmonApiException).kind)
        }
}
