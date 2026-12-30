package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.time.LocalDate
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: users can lack model permissions, so each panel succeeds or fails on its own. */
sealed interface PaperlessPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : PaperlessPanel<T>

    data object Forbidden : PaperlessPanel<Nothing>

    data object Failed : PaperlessPanel<Nothing>
}

fun <T> PaperlessPanel<T>.dataOrNull(): T? = (this as? PaperlessPanel.Available<T>)?.data

data class PaperlessFileType(
    val mimeType: String,
    val count: Long,
)

/** [inbox] is null when the server has no inbox tag. */
data class PaperlessStatistics(
    val total: Long,
    val inbox: Long?,
    val characters: Long?,
    val fileTypes: List<PaperlessFileType>,
)

data class PaperlessDocument(
    val id: Long,
    val title: String,
    val created: LocalDate?,
    val correspondentId: Long?,
    val documentTypeId: Long?,
    val tagIds: List<Long>,
)

data class PaperlessNames(
    val count: Long,
    val names: Map<Long, String>,
)

data class PaperlessDashboardSnapshot(
    val statistics: PaperlessStatistics,
    val documents: PaperlessPanel<List<PaperlessDocument>>,
    val tags: PaperlessPanel<PaperlessNames>,
    val correspondents: PaperlessPanel<PaperlessNames>,
    val documentTypes: PaperlessPanel<PaperlessNames>,
)

internal data class PaperlessNamesPage(
    val count: Long,
    val hasNext: Boolean,
    val names: Map<Long, String>,
)

private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

private fun JsonObject.long(key: String) = (get(key) as? JsonPrimitive)?.longOrNull

private fun JsonObject.requiredLong(key: String) = requireNotNull(long(key)) { "Missing $key" }

private fun JsonObject.results() = requireNotNull(get("results")) { "Missing results" }.jsonArray.mapNotNull { it as? JsonObject }

internal fun parsePaperlessStatistics(element: JsonElement): PaperlessStatistics {
    val row = element.jsonObject
    val fileTypes =
        (row["document_file_type_counts"] as? JsonArray).orEmpty().mapNotNull { item ->
            val type = item as? JsonObject ?: return@mapNotNull null
            // Servers send mime_type_count; document_count is accepted as a tolerant alternative.
            val count = type.long("mime_type_count") ?: type.long("document_count") ?: return@mapNotNull null
            PaperlessFileType(type.text("mime_type") ?: return@mapNotNull null, count)
        }
    return PaperlessStatistics(
        total = row.requiredLong("documents_total"),
        inbox = row.long("documents_inbox"),
        characters = row.long("character_count"),
        fileTypes = fileTypes.sortedByDescending { it.count },
    )
}

internal fun parsePaperlessDocuments(element: JsonElement): List<PaperlessDocument> =
    element.jsonObject
        .results()
        .mapNotNull { row ->
            PaperlessDocument(
                id = row.long("id") ?: return@mapNotNull null,
                title = row.text("title") ?: "—",
                // A date since API version 9, a date-time before: the day is always the first ten characters.
                created = row.text("created")?.let { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() },
                correspondentId = row.long("correspondent"),
                documentTypeId = row.long("document_type"),
                tagIds = (row["tags"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.longOrNull },
            )
        }.distinctBy { it.id }

internal fun parsePaperlessNames(element: JsonElement): PaperlessNamesPage {
    val page = element.jsonObject
    val names =
        page.results().mapNotNull { row ->
            val id = row.long("id") ?: return@mapNotNull null
            val name = row.text("name") ?: return@mapNotNull null
            id to name
        }
    return PaperlessNamesPage(page.requiredLong("count"), page.text("next") != null, names.toMap())
}

internal const val PAPERLESS_BULK_PATH = "documents/bulk_edit/"

internal fun paperlessBulkBody(
    documentId: Long,
    method: String,
    parameters: JsonObject?,
): JsonObject {
    val key =
        when (method) {
            "set_correspondent" -> "correspondent"
            "set_document_type" -> "document_type"
            "reprocess" -> null
            else -> throw IllegalArgumentException("Unsupported Paperless method")
        }
    if (key == null) {
        require(parameters.isNullOrEmpty())
    } else {
        require(parameters?.keys == setOf(key) && (parameters[key] as? JsonPrimitive)?.longOrNull != null)
    }
    return JsonObject(
        buildMap {
            put("documents", JsonArray(listOf(JsonPrimitive(documentId))))
            put("method", JsonPrimitive(method))
            parameters?.let { put("parameters", it) }
        },
    )
}

@Singleton
class PaperlessRepository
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

        private inner class Server(
            private val client: OkHttpClient,
            private val root: HttpUrl,
            private val token: String,
        ) {
            private fun request(
                path: String,
                vararg query: Pair<String, String>,
            ): Request.Builder {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/" + path)
                        .apply { query.forEach { (name, value) -> addQueryParameter(name, value) } }
                        .build()
                return Request
                    .Builder()
                    .url(endpoint)
                    .header("Authorization", "Token $token")
                    .header("Accept", "application/json")
            }

            fun get(
                path: String,
                vararg query: Pair<String, String>,
            ): JsonElement = execute(request(path, *query).get().build()) { json.parseToJsonElement(it.body?.string().orEmpty()) }

            fun post(
                path: String,
                jsonBody: JsonObject,
            ) {
                val body = jsonBody.toString().toRequestBody("application/json".toMediaType())
                execute(request(path).post(body).build()) { Unit }
            }

            private fun <T> execute(
                request: Request,
                read: (okhttp3.Response) -> T,
            ): T =
                client.newCall(request).execute().use { response ->
                    val success = if (request.method == "POST") response.code == 200 else response.isSuccessful
                    if (!success) {
                        val message =
                            when (response.code) {
                                401 -> R.string.error_invalid_credentials
                                403 -> R.string.error_forbidden
                                else -> R.string.error_network
                            }
                        throw HttpStatusException(response.code, context.getString(message))
                    }
                    read(response)
                }

            fun recentDocuments(): List<PaperlessDocument> =
                parsePaperlessDocuments(
                    get(
                        "documents/",
                        "page" to "1",
                        "page_size" to RECENT_DOCUMENTS.toString(),
                        "ordering" to "-created",
                        // Without an explicit selection the server also returns the full text of every document.
                        "fields" to "id,title,correspondent,document_type,created,tags",
                    ),
                )

            /**
             * Reads at most [MAX_NAME_PAGES] pages; the count always covers the whole list. Page numbers are
             * used because the "next" links can carry an internal host when the server is behind a proxy.
             */
            fun names(path: String): PaperlessNames {
                val names = mutableMapOf<Long, String>()
                var page = 1
                while (true) {
                    val result =
                        parsePaperlessNames(
                            get(path, "page" to page.toString(), "page_size" to NAMES_PAGE_SIZE.toString()),
                        )
                    names += result.names
                    if (!result.hasNext || page == MAX_NAME_PAGES) return PaperlessNames(result.count, names)
                    page++
                }
            }
        }

        private fun <T> panel(read: () -> T): PaperlessPanel<T> =
            try {
                PaperlessPanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) PaperlessPanel.Forbidden else PaperlessPanel.Failed
            } catch (_: Exception) {
                PaperlessPanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String): PaperlessDashboardSnapshot =
            withInstance(instanceId) { server, statistics ->
                val documents = async { panel { server.recentDocuments() } }
                val tags = async { panel { server.names("tags/") } }
                val correspondents = async { panel { server.names("correspondents/") } }
                val documentTypes = async { panel { server.names("document_types/") } }
                PaperlessDashboardSnapshot(
                    statistics = statistics,
                    documents = documents.await(),
                    tags = tags.await(),
                    correspondents = correspondents.await(),
                    documentTypes = documentTypes.await(),
                )
            }

        suspend fun bulkEdit(
            instanceId: String,
            documentId: Long,
            method: String,
            parameters: JSONObject?,
        ) {
            val body = paperlessBulkBody(documentId, method, parameters?.let { json.parseToJsonElement(it.toString()).jsonObject })
            withInstance(instanceId) { server, _ -> server.post(PAPERLESS_BULK_PATH, body) }
        }

        suspend fun getSummary(instanceId: String): PaperlessStatistics = withInstance(instanceId) { _, statistics -> statistics }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, PaperlessStatistics) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.PAPERLESS)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose statistics endpoint, which requires a valid token, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, PaperlessStatistics) -> T,
        ): T =
            withContext(Dispatchers.IO) {
                val token = apiKey.trim()
                require(token.isNotEmpty()) { context.getString(R.string.paperless_token_required) }
                val client =
                    tls
                        .forAllowSelfSigned(allowSelfSigned)
                        .newBuilder()
                        .followRedirects(false)
                        .build()
                var failure: Exception? = null
                for (base in listOfNotNull(url, fallback).map { it.trim() }.filter { it.isNotBlank() }.distinct()) {
                    val connection =
                        try {
                            val server = Server(client, (if ("://" in base) base else "https://$base").toHttpUrl(), token)
                            val response = server.get("statistics/")
                            val statistics =
                                runCatching { parsePaperlessStatistics(response) }.getOrNull()
                                    ?: error(context.getString(R.string.error_parsing))
                            server to statistics
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            failure = e
                            null
                        }
                    if (connection != null) return@withContext read(connection.first, connection.second)
                }
                throw failure ?: IllegalArgumentException(context.getString(R.string.login_error_url_required))
            }

        private companion object {
            const val RECENT_DOCUMENTS = 10
            const val NAMES_PAGE_SIZE = 250
            const val MAX_NAME_PAGES = 4
        }
    }
