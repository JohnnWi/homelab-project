package com.homelab.app.data.repository

import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class VikunjaRepositoryTest {
    private fun page(raw: String) = Json.parseToJsonElement(raw).jsonArray

    @Test
    fun projectsAllowMissingDescriptionAndUnknownFields() {
        val projects =
            parseVikunjaProjects(
                page(
                    """
            [{"id":4,"title":"Inbox","is_archived":false,"owner":{"id":9}},
             {"id":5,"title":"Old","is_archived":true,"description":"Fixture"}]
        """,
                ),
            )
        assertEquals(VikunjaProject(4, "Inbox"), projects.first())
        assertTrue(projects.last().archived)
        assertEquals("Fixture", projects.last().description)
    }

    @Test
    fun zeroAndMissingDeadlinesAreAbsent() {
        val tasks =
            parseVikunjaTasks(
                page(
                    """
            [{"id":1,"title":"A","due_date":"0001-01-01T00:00:00Z","priority":0},
             {"id":2,"title":"B"},
             {"id":3,"title":"C","project_id":4,"identifier":"X-3","priority":5,
              "due_date":"2026-03-20T14:30:00+01:00"}]
        """,
                ),
            ).map { it.task }
        assertNull(tasks[0].dueDate)
        assertNull(tasks[1].dueDate)
        assertEquals(0, tasks[1].priority)
        assertEquals(5, tasks[2].priority)
        assertEquals(4L, tasks[2].projectId)
        assertEquals(Instant.parse("2026-03-20T13:30:00Z"), tasks[2].dueDate)
    }

    @Test
    fun completeAndReopenPreserveEveryOtherField() {
        val original =
            page(
                """
            [{"id":12,"title":"Fixture","done":false,"labels":[{"id":8}],
              "description":null,"extra":{"flag":true},"priority":2}]
        """,
            )
        val completed = parseVikunjaTasks(original).single().withDone(true)
        assertEquals(JsonPrimitive(true), completed["done"])
        assertEquals(original.single().jsonObject - "done", completed - "done")
        val reopened = parseVikunjaTasks(page("[$completed]")).single().withDone(false)
        assertEquals(original.single(), reopened)
    }

    private fun repository(reply: (Request) -> Pair<Int, String>): VikunjaRepository {
        val client =
            OkHttpClient
                .Builder()
                .addInterceptor { chain ->
                    val request = chain.request()
                    assertEquals("Bearer tk_fixture", request.header("Authorization"))
                    val (code, body) = reply(request)
                    Response
                        .Builder()
                        .request(request)
                        .protocol(Protocol.HTTP_1_1)
                        .code(code)
                        .message("Fixture")
                        .body(body.toResponseBody())
                        .header("x-pagination-total-pages", "2")
                        .build()
                }.build()
        val instances = mockk<ServiceInstancesRepository>()
        coEvery { instances.getInstance("test") } returns
            ServiceInstance(
                "test",
                ServiceType.VIKUNJA,
                "Fixture",
                "https://primary.invalid/base",
                apiKey = "tk_fixture",
                fallbackUrl = "https://fallback.invalid",
            )
        val tls = mockk<TlsClientSelector>()
        every { tls.forAllowSelfSigned(false) } returns client
        return VikunjaRepository(instances, tls, Json, mockk(relaxed = true))
    }

    @Test
    fun dashboardReadsEveryPageAndFiltersTasks() =
        runBlocking {
            val repo =
                repository { request ->
                    val url = request.url
                    val n = url.queryParameter("page")
                    if (n != null) assertEquals("50", url.queryParameter("per_page"))
                    when (url.encodedPath) {
                        "/base/api/v1/info" -> 200 to """{"version":"fixture"}"""
                        "/base/api/v1/projects" -> 200 to """[{"id":$n,"title":"P$n"}]"""
                        else -> {
                            assertEquals("done = false", url.queryParameter("filter"))
                            assertEquals("due_date", url.queryParameter("sort_by"))
                            assertEquals("asc", url.queryParameter("order_by"))
                            200 to """[{"id":$n,"title":"Task $n"}]"""
                        }
                    }
                }
            val snapshot = repo.getDashboard("test")
            assertEquals("fixture", snapshot.version)
            assertEquals(2, snapshot.projects.size)
            assertEquals(4, snapshot.openCount)
        }

    @Test
    fun credentialsDistinguishUnauthorizedFromForbidden() =
        runBlocking {
            val repo = repository { 403 to "{}" }
            repo.authenticate("https://primary.invalid", "tk_fixture", null, false)
            assertTrue(repo.getDashboard("test").forbidden)
            val rejected = repository { 401 to "{}" }
            val failure =
                runCatching {
                    rejected.authenticate("https://primary.invalid", "tk_fixture", null, false)
                }.exceptionOrNull()
            assertTrue(failure is IllegalStateException)
        }

    @Test
    fun ambiguousWritesNeverReachFallback() =
        runBlocking {
            val writes = mutableListOf<String>()
            val repo =
                repository { request ->
                    assertEquals("primary.invalid", request.url.host)
                    if (request.method == "GET") return@repository 200 to "[]"
                    writes.add(request.method + " " + request.url.encodedPath)
                    val buffer = Buffer()
                    requireNotNull(request.body).writeTo(buffer)
                    val sent = Json.parseToJsonElement(buffer.readUtf8())
                    if (request.method == "PUT") {
                        assertEquals(Json.parseToJsonElement("""{"title":"Test"}"""), sent)
                        503 to "{}"
                    } else {
                        assertEquals(Json.parseToJsonElement("""{"id":9,"title":"A","extra":7,"done":true}"""), sent)
                        throw java.net.SocketTimeoutException()
                    }
                }
            val record = parseVikunjaTasks(page("""[{"id":9,"title":"A","extra":7,"done":false}]""")).single()
            assertTrue(runCatching { repo.addTask("test", 4, "Test") }.exceptionOrNull() is IllegalStateException)
            assertTrue(runCatching { repo.setDone("test", record, true) }.exceptionOrNull() is java.net.SocketTimeoutException)
            assertEquals(listOf("PUT /base/api/v1/projects/4/tasks", "POST /base/api/v1/tasks/9"), writes)
        }
}
