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
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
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
import java.time.Instant
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: each panel succeeds or fails on its own. */
sealed interface LinkdingPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : LinkdingPanel<T>

    data object Forbidden : LinkdingPanel<Nothing>

    data object Failed : LinkdingPanel<Nothing>
}

fun <T> LinkdingPanel<T>.dataOrNull(): T? = (this as? LinkdingPanel.Available<T>)?.data

data class LinkdingProfile(
    val id: Long?,
    val username: String?,
)

data class LinkdingBookmark(
    val id: Long,
    val url: String,
    val title: String,
    val description: String,
    val archived: Boolean,
    val unread: Boolean,
    val shared: Boolean,
    val tags: List<String>,
    val added: Instant?,
)

data class LinkdingTag(
    val id: Long,
    val name: String,
    val added: Instant?,
)

data class LinkdingPage<T>(
    val count: Long,
    val results: List<T>,
)

data class LinkdingSummary(
    val username: String?,
    val active: Long,
    val tags: Long,
)

data class LinkdingDashboardSnapshot(
    val profile: LinkdingProfile,
    val bookmarks: LinkdingPanel<LinkdingPage<LinkdingBookmark>>,
    val archived: LinkdingPanel<Long>,
    val tags: LinkdingPanel<LinkdingPage<LinkdingTag>>,
)

private fun JsonObject.string(key: String) = (get(key) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull

private fun JsonObject.added() = string("date_added")?.let { runCatching { Instant.parse(it) }.getOrNull() }

private fun JsonObject.flag(key: String) = get(key)?.jsonPrimitive?.booleanOrNull ?: false

internal fun parseLinkdingProfile(response: JsonElement) =
    with(response.jsonObject) {
        // Some releases expose only preferences and version on the profile endpoint.
        val username = string("username")?.takeIf { it.isNotBlank() }
        require(username != null || string("theme") != null)
        LinkdingProfile(get("id")?.jsonPrimitive?.longOrNull, username)
    }

internal fun parseLinkdingCount(response: JsonElement) =
    response.jsonObject
        .getValue("count")
        .jsonPrimitive.long
        .also { require(it >= 0) }

internal fun parseLinkdingBookmarks(response: JsonElement) =
    LinkdingPage(
        parseLinkdingCount(response),
        response.jsonObject.getValue("results").jsonArray.take(10).map {
            with(it.jsonObject) {
                val url = requireNotNull(string("url"))
                val title = string("title").orEmpty().ifBlank { string("website_title").orEmpty().ifBlank { url } }
                LinkdingBookmark(
                    getValue("id").jsonPrimitive.long,
                    url,
                    title,
                    string("description").orEmpty(),
                    flag("is_archived"),
                    flag("unread"),
                    flag("shared"),
                    get("tag_names")?.jsonArray.orEmpty().mapNotNull { tag -> tag.jsonPrimitive.contentOrNull },
                    added(),
                )
            }
        },
    )

internal fun parseLinkdingTags(response: JsonElement) =
    LinkdingPage(
        parseLinkdingCount(response),
        response.jsonObject.getValue("results").jsonArray.take(100).map {
            with(it.jsonObject) {
                LinkdingTag(getValue("id").jsonPrimitive.long, requireNotNull(string("name")), added())
            }
        },
    )

@Singleton
class LinkdingRepository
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
                limit: Int? = null,
            ): JsonElement {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/" + path)
                        .apply {
                            if (limit != null) {
                                addQueryParameter("limit", limit.toString())
                                addQueryParameter("offset", "0")
                            }
                        }.build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("Authorization", "Token $token")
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

        private fun <T> panel(read: () -> T): LinkdingPanel<T> =
            try {
                LinkdingPanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) LinkdingPanel.Forbidden else LinkdingPanel.Failed
            } catch (_: Exception) {
                LinkdingPanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String): LinkdingDashboardSnapshot =
            withInstance(instanceId) { server, profile ->
                val bookmarks = async { panel { parseLinkdingBookmarks(server.request("api/bookmarks/", 10)) } }
                val tags = async { panel { parseLinkdingTags(server.request("api/tags/", 100)) } }
                val archived = panel { parseLinkdingCount(server.request("api/bookmarks/archived/", 1)) }
                LinkdingDashboardSnapshot(profile, bookmarks.await(), archived, tags.await())
            }

        suspend fun getSummary(instanceId: String): LinkdingSummary =
            withInstance(instanceId) { server, profile ->
                val active = async { parseLinkdingCount(server.request("api/bookmarks/", 10)) }
                val tags = parseLinkdingCount(server.request("api/tags/", 100))
                LinkdingSummary(profile.username, active.await(), tags)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, LinkdingProfile) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.LINKDING)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose authorization endpoint, which requires a valid key, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, LinkdingProfile) -> T,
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
                            val response = server.request("api/user/profile/")
                            val info =
                                runCatching { parseLinkdingProfile(response) }.getOrNull()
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
