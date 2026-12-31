package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.DockhandApi
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import okhttp3.Request
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DockhandRepositoryTest {
    private val http = RepositoryFixtures()
    private val api = http.retrofit.create(DockhandApi::class.java)
    private val repository = DockhandRepository(api, http.tls, mockk<ServiceInstancesRepository>())

    private fun Request.bodyText(): String {
        val buffer = Buffer()
        body?.writeTo(buffer)
        return buffer.readUtf8()
    }

    private fun loginRequests() = http.requests.filter { it.url.encodedPath == "/api/auth/login" }

    @Test
    fun `authenticate asks for the MFA code instead of spraying attempts`() =
        runTest {
            http.enqueue("""{"requiresMfa":true}""")

            val error =
                runCatching {
                    repository.authenticate(
                        url = "https://lab.invalid",
                        username = "admin",
                        password = "secret",
                        mfaCode = "",
                    )
                }.exceptionOrNull()

            assertEquals(
                "Two-factor authentication code required",
                (error as IllegalStateException).message,
            )
            assertEquals(1, http.requests.size)
            val body = http.requests.single().bodyText()
            assertTrue(body.contains("\"provider\":\"local\""))
            assertFalse(body.contains("mfaToken"))
        }

    @Test
    fun `authenticate completes the two-step MFA login`() =
        runTest {
            http.enqueue("""{"requiresMfa":true}""")
            http.enqueue(
                """{"success":true}""",
                headers = listOf("Set-Cookie" to "dockhand_session=session-123; Path=/; HttpOnly"),
            )
            http.enqueue("""{"containersRunning":2,"containersTotal":3}""")

            val cookie =
                repository.authenticate(
                    url = "https://lab.invalid",
                    username = "admin",
                    password = "secret",
                    mfaCode = "123456",
                )

            assertEquals("dockhand_session=session-123", cookie)
            val logins = loginRequests()
            assertEquals(2, logins.size)
            assertFalse(logins[0].bodyText().contains("mfaToken"))
            val secondBody = logins[1].bodyText()
            assertTrue(secondBody.contains("\"mfaToken\":\"123456\""))
            assertTrue(secondBody.contains("\"provider\":\"local\""))
            val dashboard = http.requests.last()
            assertEquals("/api/dashboard/stats", dashboard.url.encodedPath)
            assertEquals("dockhand_session=session-123", dashboard.header("Cookie"))
        }

    @Test
    fun `authenticate reports a wrong MFA code faithfully`() =
        runTest {
            http.enqueue("""{"requiresMfa":true}""")
            http.enqueue("""{"error":"Invalid MFA code"}""", 401)

            val error =
                runCatching {
                    repository.authenticate(
                        url = "https://lab.invalid",
                        username = "admin",
                        password = "secret",
                        mfaCode = "000000",
                    )
                }.exceptionOrNull()

            assertEquals("Invalid MFA code", (error as IllegalStateException).message)
            assertEquals(2, loginRequests().size)
        }

    @Test
    fun `authenticate surfaces the server error on bad credentials`() =
        runTest {
            http.enqueue("""{"error":"Invalid username or password"}""", 401)

            val error =
                runCatching {
                    repository.authenticate(
                        url = "https://lab.invalid",
                        username = "admin",
                        password = "wrong",
                        mfaCode = "",
                    )
                }.exceptionOrNull()

            assertEquals("Invalid username or password", (error as IllegalStateException).message)
            assertEquals(1, http.requests.size)
        }

    @Test
    fun `authenticate returns the session cookie after verifying the dashboard`() =
        runTest {
            http.enqueue(
                """{"success":true}""",
                headers = listOf("Set-Cookie" to "dockhand_session=session-xyz; Path=/; HttpOnly"),
            )
            http.enqueue("""{"containersRunning":1}""")

            val cookie =
                repository.authenticate(
                    url = "https://lab.invalid",
                    username = "admin",
                    password = "secret",
                    mfaCode = "",
                )

            assertEquals("dockhand_session=session-xyz", cookie)
            assertEquals(2, http.requests.size)
            assertEquals(
                "/api/dashboard/stats",
                http.requests
                    .last()
                    .url.encodedPath,
            )
        }
}
