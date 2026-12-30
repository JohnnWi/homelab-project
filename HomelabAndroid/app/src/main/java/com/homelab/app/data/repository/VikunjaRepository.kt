package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okio.BufferedSink
import java.time.Instant
import javax.inject.Inject
import javax.inject.Singleton

@Serializable
data class VikunjaProject(
    val id: Long,
    val title: String,
    @SerialName("is_archived") val archived: Boolean = false,
    val description: String? = null,
)

@Serializable
data class VikunjaTask(
    val id: Long,
    val title: String,
    val done: Boolean = false,
    @SerialName("due_date") private val due: String? = null,
    val priority: Int = 0,
    @SerialName("project_id") val projectId: Long? = null,
    val identifier: String? = null,
    val created: String? = null,
    val updated: String? = null,
) {
    val dueDate: Instant?
        get() =
            due
                ?.takeUnless { it.startsWith("0001-01-01T00:00:00") }
                ?.let { runCatching { Instant.parse(it) }.getOrNull() }
}

// The update endpoint replaces the whole object, including fields unknown to this client.
class VikunjaTaskRecord(
    val task: VikunjaTask,
    private val original: JsonObject,
) {
    fun withDone(done: Boolean) = JsonObject(original + ("done" to JsonPrimitive(done)))
}

private val parser =
    Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
    }

internal fun parseVikunjaProjects(page: JsonArray) = parser.decodeFromJsonElement<List<VikunjaProject>>(page)

internal fun parseVikunjaTasks(page: JsonArray) =
    page.map {
        VikunjaTaskRecord(parser.decodeFromJsonElement(it), it.jsonObject)
    }

data class VikunjaDashboardSnapshot(
    val version: String,
    val projects: List<VikunjaProject>,
    val tasks: Map<Long, List<VikunjaTaskRecord>>,
    val forbidden: Boolean = false,
) {
    val openCount = tasks.values.sumOf { it.size }
}

@Singleton
class VikunjaRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        private val json: Json,
        @param:ApplicationContext private val context: Context,
    ) {
        private class HttpStatusException(
            val code: Int,
            message: String,
        ) : IllegalStateException(message)

        private data class Page(
            val body: JsonElement,
            val pages: Int,
        )

        private inner class Server(
            val client: OkHttpClient,
            val root: HttpUrl,
            val key: String,
        ) {
            fun request(
                path: String,
                page: Int? = null,
                body: JsonObject? = null,
                method: String = "GET",
            ): Page {
                val url =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/v1/" + path)
                        .apply {
                            if (page != null) {
                                addQueryParameter("page", page.toString())
                                addQueryParameter("per_page", "50")
                                if (path.endsWith("/tasks")) {
                                    addQueryParameter("filter", "done = false")
                                    addQueryParameter("sort_by", "due_date")
                                    addQueryParameter("order_by", "asc")
                                }
                            }
                        }.build()
                val request =
                    Request
                        .Builder()
                        .url(url)
                        .header("Authorization", "Bearer $key")
                        .header("Accept", "application/json")
                        .apply {
                            if (body != null) {
                                method(
                                    method,
                                    object : RequestBody() {
                                        private val bytes = body.toString().encodeToByteArray()

                                        override fun contentType() = "application/json".toMediaType()

                                        override fun contentLength() = bytes.size.toLong()

                                        override fun isOneShot() = true

                                        override fun writeTo(sink: BufferedSink) {
                                            sink.write(bytes)
                                        }
                                    },
                                )
                            }
                        }.build()
                return client.newCall(request).execute().use { response ->
                    if (!response.isSuccessful || (body == null && response.code != 200)) {
                        val message =
                            when (response.code) {
                                401 -> R.string.error_invalid_credentials
                                403 -> R.string.vikunja_permissions
                                in 500..599 -> R.string.error_server
                                else -> R.string.error_network
                            }
                        throw HttpStatusException(response.code, context.getString(message))
                    }
                    Page(
                        if (body == null) json.parseToJsonElement(response.body?.string().orEmpty()) else JsonNull,
                        response.header("x-pagination-total-pages")?.toIntOrNull()?.coerceIn(1, 20) ?: 1,
                    )
                }
            }

            fun <T> all(
                path: String,
                first: Page = request(path, 1),
                parse: (JsonArray) -> List<T>,
            ) = (1..first.pages).flatMap { number ->
                val page = if (number == 1) first else request(path, number)
                parse(page.body.jsonArray)
            }
        }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> Unit }
        }

        suspend fun getSummary(instanceId: String) = getDashboard(instanceId)

        suspend fun getDashboard(instanceId: String) =
            withInstance(instanceId) { server, first ->
                val version =
                    try {
                        server
                            .request("info")
                            .body.jsonObject["version"]
                            ?.jsonPrimitive
                            ?.contentOrNull ?: "—"
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        if (e is HttpStatusException && e.code == 401) throw e
                        "—"
                    }
                try {
                    val projects = first?.let { server.all("projects", it, ::parseVikunjaProjects) }.orEmpty()
                    val tasks =
                        coroutineScope {
                            // Bound concurrent per-project requests, including during Home refresh.
                            val reads = Dispatchers.IO.limitedParallelism(4)
                            projects
                                .map { project ->
                                    async(reads) {
                                        project.id to
                                            server
                                                .all("projects/${project.id}/tasks", parse = ::parseVikunjaTasks)
                                                .filterNot { it.task.done }
                                    }
                                }.awaitAll()
                                .toMap()
                        }
                    VikunjaDashboardSnapshot(version, projects, tasks, forbidden = first == null)
                } catch (e: HttpStatusException) {
                    if (e.code != 403) throw e
                    VikunjaDashboardSnapshot(version, emptyList(), emptyMap(), forbidden = true)
                }
            }

        suspend fun addTask(
            instanceId: String,
            projectId: Long,
            title: String,
        ) {
            require(title.isNotBlank())
            withInstance(instanceId) { server, _ ->
                server.request("projects/$projectId/tasks", body = buildJsonObject { put("title", title.trim()) }, method = "PUT")
            }
        }

        suspend fun setDone(
            instanceId: String,
            record: VikunjaTaskRecord,
            done: Boolean,
        ) {
            withInstance(instanceId) { server, _ ->
                server.request("tasks/${record.task.id}", body = record.withDone(done), method = "POST")
            }
        }

        private suspend fun <T> withInstance(
            instanceId: String,
            action: suspend (Server, Page?) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.VIKUNJA)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, action)
        }

        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            action: suspend (Server, Page?) -> T,
        ): T =
            withContext(Dispatchers.IO) {
                val key = apiKey.trim()
                require(key.isNotEmpty() && key.all { it.code in 33..126 }) { context.getString(R.string.login_error_api_key_required) }
                val client =
                    tls
                        .forAllowSelfSigned(allowSelfSigned)
                        .newBuilder()
                        .followRedirects(false)
                        .build()
                var failure: Exception? = null
                for (base in listOfNotNull(url, fallback).map { it.trim() }.filter { it.isNotBlank() }.distinct()) {
                    val server: Server
                    val first: Page?
                    try {
                        server = Server(client, (if ("://" in base) base else "https://$base").toHttpUrl(), key)
                        first =
                            try {
                                server.request("projects", 1).also { parseVikunjaProjects(it.body.jsonArray) }
                            } catch (e: HttpStatusException) {
                                if (e.code != 403) throw e
                                null
                            }
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        if (e is HttpStatusException && e.code == 401) throw e
                        failure = e
                        continue
                    }
                    // Only the read probe may fall back. Never replay a mutation on another URL.
                    return@withContext action(server, first)
                }
                throw failure ?: IllegalArgumentException(context.getString(R.string.login_error_url_required))
            }
    }
