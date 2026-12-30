package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.PterodactylApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class PterodactylRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(PterodactylApi::class.java)
    private val repository = PterodactylRepository(api, http.tls, http.json)

    @Test
    fun `servers unwrap attributes and default installation state`() =
        runTest {
            http.enqueue(
                """
                {"object":"list","data":[{"object":"server","attributes":{
                  "identifier":"abc12345","uuid":"abc12345-1234-4567-8123-123456789012",
                  "name":"Survival","server_owner":true,"is_suspended":true
                }}]}
                """.trimIndent(),
            )
            val server = repository.getServers("lab").single()
            assertEquals("Survival", server.name)
            assertEquals(true, server.isOwner)
            assertEquals(true, server.isSuspended)
            assertEquals(false, server.isInstalling)
        }

    @Test
    fun `empty account has no servers`() =
        runTest {
            http.enqueue("""{"object":"list","data":[]}""")
            assertEquals(0, repository.getServers("lab").size)
        }

    @Test
    fun `forbidden and malformed responses have distinct causes`() =
        runTest {
            http.enqueue("""{"errors":[{"code":"AccessDeniedHttpException"}]}""", 403)
            http.enqueue("{")
            val denied = runCatching { repository.getServers("lab") }.exceptionOrNull()
            val broken = runCatching { repository.getServers("lab") }.exceptionOrNull()
            assertEquals(PterodactylApiException.Kind.INVALID_CREDENTIALS, (denied as PterodactylApiException).kind)
            assertEquals(PterodactylApiException.Kind.SERVER_ERROR, (broken as PterodactylApiException).kind)
        }
}
