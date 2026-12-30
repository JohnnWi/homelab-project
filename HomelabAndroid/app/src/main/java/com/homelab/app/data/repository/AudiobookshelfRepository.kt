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
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.longOrNull
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: users can lack library permissions, so each panel succeeds or fails on its own. */
sealed interface AudiobookshelfPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : AudiobookshelfPanel<T>

    data object Forbidden : AudiobookshelfPanel<Nothing>

    data object Failed : AudiobookshelfPanel<Nothing>
}

fun <T> AudiobookshelfPanel<T>.dataOrNull(): T? = (this as? AudiobookshelfPanel.Available<T>)?.data

data class ShelfLibrary(
    val id: String,
    val name: String,
    val type: String,
    val count: Long? = null,
)

data class ShelfItem(
    val title: String,
    val library: String,
    val addedAt: Long,
)

data class AudiobookshelfSummary(
    val username: String,
    val libraries: Int,
    val total: Long?,
)

data class AudiobookshelfDashboardSnapshot(
    val libraries: AudiobookshelfPanel<List<ShelfLibrary>>,
    val recent: AudiobookshelfPanel<List<ShelfItem>>,
    val progress: AudiobookshelfPanel<Int>,
)

// Bound the number of per-library count requests, even on large shared servers.
internal const val SHELF_LIBRARY_LIMIT = 20
private const val RECENT_LIMIT = 10

private fun JsonObject.text(key: String) =
    requireNotNull(
        (get(key) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull?.takeIf { it.isNotBlank() },
    )

internal fun parseShelfUsername(response: JsonElement) =
    response.jsonObject
        .getValue("user")
        .jsonObject
        .text("username")

internal fun parseShelfLibraries(response: JsonElement) =
    response.jsonObject.getValue("libraries").jsonArray.map {
        val library = it.jsonObject
        ShelfLibrary(library.text("id"), library.text("name"), library.text("mediaType"))
    }

internal fun parseShelfCount(response: JsonElement) =
    ((response as? JsonObject)?.get("total") as? JsonPrimitive)?.longOrNull?.takeIf { it >= 0 }

internal fun parseShelfItems(
    response: JsonElement,
    library: String,
) = response.jsonObject.getValue("results").jsonArray.map {
    val item = it.jsonObject
    val metadata =
        item
            .getValue("media")
            .jsonObject
            .getValue("metadata")
            .jsonObject
    ShelfItem(metadata.text("title"), library, item.getValue("addedAt").jsonPrimitive.long)
}

internal fun recentShelfItems(items: List<ShelfItem>) = items.sortedByDescending { it.addedAt }.take(RECENT_LIMIT)

internal fun parseShelfProgress(response: JsonElement) =
    response.jsonObject.getValue("mediaProgress").jsonArray.count {
        !it.jsonObject
            .getValue("isFinished")
            .jsonPrimitive.boolean
    }

internal fun shelfTotal(libraries: List<ShelfLibrary>): Long? {
    var total = 0L
    for (library in libraries) total += library.count ?: return null
    return total
}

@Singleton
class AudiobookshelfRepository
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
            fun request(
                path: String,
                libraryId: String? = null,
                limit: Int = 1,
            ): JsonElement {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/" + path)
                        .apply {
                            if (libraryId != null) {
                                require(libraryId != "." && libraryId != "..")
                                addPathSegment(libraryId)
                                addPathSegment("items")
                                addQueryParameter("limit", limit.toString())
                                addQueryParameter("page", "0")
                                addQueryParameter("sort", "addedAt")
                                addQueryParameter("desc", "1")
                            }
                        }.build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("Authorization", "Bearer $token")
                        .header("Accept", "application/json")
                        // The server exposes this read-only credential check as POST only.
                        .apply { if (path == "authorize") post(ByteArray(0).toRequestBody()) }
                        .build()
                return client.newCall(request).execute().use { response ->
                    if (response.code != 200) {
                        val message =
                            when (response.code) {
                                401, 403 -> R.string.error_invalid_credentials
                                else -> R.string.error_network
                            }
                        throw HttpStatusException(response.code, context.getString(message))
                    }
                    try {
                        json.parseToJsonElement(response.body?.string().orEmpty())
                    } catch (_: kotlinx.serialization.SerializationException) {
                        error(context.getString(R.string.error_parsing))
                    }
                }
            }
        }

        private fun <T> panel(read: () -> T): AudiobookshelfPanel<T> =
            try {
                AudiobookshelfPanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) AudiobookshelfPanel.Forbidden else AudiobookshelfPanel.Failed
            } catch (_: Exception) {
                AudiobookshelfPanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        private suspend fun pages(
            server: Server,
            libraries: List<ShelfLibrary>,
            limit: Int,
        ) = kotlinx.coroutines.coroutineScope {
            libraries
                .take(SHELF_LIBRARY_LIMIT)
                .map { library ->
                    async { panel { server.request("libraries", library.id, limit) } }
                }.awaitAll()
        }

        private fun counts(
            libraries: List<ShelfLibrary>,
            pages: List<AudiobookshelfPanel<JsonElement>>,
        ) = libraries.mapIndexed { index, library ->
            library.copy(count = pages.getOrNull(index)?.dataOrNull()?.let(::parseShelfCount))
        }

        suspend fun getDashboard(instanceId: String): AudiobookshelfDashboardSnapshot =
            withInstance(instanceId) { server, _ ->
                val progress = async { panel { parseShelfProgress(server.request("me")) } }
                val libraries = panel { parseShelfLibraries(server.request("libraries")) }
                when (libraries) {
                    AudiobookshelfPanel.Forbidden ->
                        AudiobookshelfDashboardSnapshot(
                            AudiobookshelfPanel.Forbidden,
                            AudiobookshelfPanel.Forbidden,
                            progress.await(),
                        )
                    AudiobookshelfPanel.Failed ->
                        AudiobookshelfDashboardSnapshot(
                            AudiobookshelfPanel.Failed,
                            AudiobookshelfPanel.Failed,
                            progress.await(),
                        )
                    is AudiobookshelfPanel.Available -> {
                        val list = libraries.data
                        val pages = pages(server, list, RECENT_LIMIT)
                        val recent =
                            panel {
                                recentShelfItems(
                                    pages.flatMapIndexed { index, page ->
                                        parseShelfItems(requireNotNull(page.dataOrNull()), list[index].name)
                                    },
                                )
                            }
                        AudiobookshelfDashboardSnapshot(
                            AudiobookshelfPanel.Available(counts(list, pages)),
                            recent,
                            progress.await(),
                        )
                    }
                }
            }

        suspend fun getSummary(instanceId: String): AudiobookshelfSummary =
            withInstance(instanceId) { server, username ->
                val libraries = parseShelfLibraries(server.request("libraries"))
                val total =
                    if (libraries.size > SHELF_LIBRARY_LIMIT) {
                        null
                    } else {
                        shelfTotal(counts(libraries, pages(server, libraries, 1)))
                    }
                AudiobookshelfSummary(username, libraries.size, total)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, String) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.AUDIOBOOKSHELF)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose authorization endpoint, which requires a valid key, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, String) -> T,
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
                    val connection =
                        try {
                            val server = Server(client, (if ("://" in base) base else "https://$base").toHttpUrl(), key)
                            val response = server.request("authorize")
                            val info =
                                runCatching { parseShelfUsername(response) }.getOrNull()
                                    ?: error(context.getString(R.string.error_parsing))
                            server to info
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
    }
