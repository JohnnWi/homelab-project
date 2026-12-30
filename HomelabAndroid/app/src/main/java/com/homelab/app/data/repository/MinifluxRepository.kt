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
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.decodeFromJsonElement
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import java.time.Instant
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: each panel succeeds or fails on its own. */
sealed interface MinifluxPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : MinifluxPanel<T>

    data object Forbidden : MinifluxPanel<Nothing>

    data object Failed : MinifluxPanel<Nothing>
}

fun <T> MinifluxPanel<T>.dataOrNull(): T? = (this as? MinifluxPanel.Available<T>)?.data

@Serializable
data class MinifluxProfile(
    val id: Long,
    val username: String,
    @SerialName("is_admin") val isAdmin: Boolean = false,
)

@Serializable
data class MinifluxCategory(
    val id: Long,
    val title: String,
)

@Serializable
data class MinifluxFeed(
    val id: Long,
    val title: String,
    @SerialName("site_url") val siteUrl: String = "",
    @SerialName("feed_url") val feedUrl: String = "",
    @SerialName("parsing_error_count") val parsingErrorCount: Long = 0,
    val disabled: Boolean = false,
    val category: MinifluxCategory? = null,
)

@Serializable
data class MinifluxCounters(
    val reads: Map<String, Long>,
    val unreads: Map<String, Long>,
) {
    val read: Long get() = reads.values.sum()
    val unread: Long get() = unreads.values.sum()
}

@Serializable
data class MinifluxEntryFeed(
    val id: Long,
    val title: String,
)

@Serializable
data class MinifluxEntry(
    val id: Long,
    val title: String,
    val url: String = "",
    val status: String = "",
    val starred: Boolean = false,
    @SerialName("published_at") private val published: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
    val feed: MinifluxEntryFeed? = null,
) {
    val publishedAt: Instant? get() = published?.let { runCatching { Instant.parse(it) }.getOrNull() }
}

@Serializable
data class MinifluxEntries(
    val total: Long,
    val entries: List<MinifluxEntry>,
)

data class MinifluxSummary(
    val username: String,
    val feeds: Int,
    val unread: Long,
)

data class MinifluxDashboardSnapshot(
    val profile: MinifluxProfile,
    val feeds: MinifluxPanel<List<MinifluxFeed>>,
    val categories: MinifluxPanel<List<MinifluxCategory>>,
    val counters: MinifluxPanel<MinifluxCounters>,
    val entries: MinifluxPanel<MinifluxEntries>,
)

private val minifluxJson = Json { ignoreUnknownKeys = true }

internal fun parseMinifluxProfile(response: JsonElement) =
    minifluxJson.decodeFromJsonElement<MinifluxProfile>(response).also { require(it.username.isNotBlank()) }

internal fun parseMinifluxFeeds(response: JsonElement) = minifluxJson.decodeFromJsonElement<List<MinifluxFeed>>(response)

internal fun parseMinifluxCategories(response: JsonElement) = minifluxJson.decodeFromJsonElement<List<MinifluxCategory>>(response)

internal fun parseMinifluxCounters(response: JsonElement) = minifluxJson.decodeFromJsonElement<MinifluxCounters>(response)

internal fun parseMinifluxEntries(response: JsonElement) = minifluxJson.decodeFromJsonElement<MinifluxEntries>(response)

@Singleton
class MinifluxRepository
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
            fun request(path: String): JsonElement {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/v1/" + path)
                        .apply {
                            if (path == "entries") {
                                addQueryParameter("status", "unread")
                                addQueryParameter("limit", "10")
                                addQueryParameter("order", "published_at")
                                addQueryParameter("direction", "desc")
                            }
                        }.build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("X-Auth-Token", token)
                        .header("Accept", "application/json")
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

        private fun <T> panel(read: () -> T): MinifluxPanel<T> =
            try {
                MinifluxPanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) MinifluxPanel.Forbidden else MinifluxPanel.Failed
            } catch (_: Exception) {
                MinifluxPanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String): MinifluxDashboardSnapshot =
            withInstance(instanceId) { server, profile ->
                val feeds = async { panel { parseMinifluxFeeds(server.request("feeds")) } }
                val categories = async { panel { parseMinifluxCategories(server.request("categories")) } }
                val counters = async { panel { parseMinifluxCounters(server.request("feeds/counters")) } }
                val entries = panel { parseMinifluxEntries(server.request("entries")) }
                MinifluxDashboardSnapshot(profile, feeds.await(), categories.await(), counters.await(), entries)
            }

        suspend fun getSummary(instanceId: String): MinifluxSummary =
            withInstance(instanceId) { server, profile ->
                val feeds = async { parseMinifluxFeeds(server.request("feeds")) }
                val counters = parseMinifluxCounters(server.request("feeds/counters"))
                MinifluxSummary(profile.username, feeds.await().size, counters.unread)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, MinifluxProfile) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.MINIFLUX)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose authorization endpoint, which requires a valid key, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, MinifluxProfile) -> T,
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
                            val response = server.request("me")
                            val info =
                                runCatching { parseMinifluxProfile(response) }.getOrNull()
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
