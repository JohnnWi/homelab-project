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
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: API keys can be scoped, so each panel succeeds or fails on its own. */
sealed interface ImmichPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : ImmichPanel<T>

    data object Forbidden : ImmichPanel<Nothing>

    data object Failed : ImmichPanel<Nothing>
}

fun <T> ImmichPanel<T>.dataOrNull(): T? = (this as? ImmichPanel.Available<T>)?.data

data class ImmichAbout(
    val build: String?,
    val components: List<String>,
)

data class ImmichUser(
    val name: String,
    val quotaSize: Long?,
    val quotaUsage: Long?,
)

data class ImmichAssetStats(
    val images: Long,
    val videos: Long,
    val total: Long,
)

data class ImmichUserUsage(
    val id: String,
    val name: String,
    val photos: Long,
    val videos: Long,
    val usage: Long,
)

data class ImmichServerStats(
    val photos: Long,
    val videos: Long,
    val usage: Long,
    val users: List<ImmichUserUsage>,
)

data class ImmichAlbum(
    val id: String,
    val name: String,
    val assetCount: Long,
    val shared: Boolean,
)

data class ImmichDashboardSnapshot(
    val version: String,
    val about: ImmichPanel<ImmichAbout>,
    val user: ImmichPanel<ImmichUser>,
    val assets: ImmichPanel<ImmichAssetStats>,
    val server: ImmichPanel<ImmichServerStats>,
    val albums: ImmichPanel<List<ImmichAlbum>>,
)

data class ImmichSummary(
    val version: String,
    val assets: ImmichAssetStats?,
    val serverUsage: Long?,
)

private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

private fun JsonObject.long(key: String) = (get(key) as? JsonPrimitive)?.longOrNull

private fun JsonObject.requiredLong(key: String) = requireNotNull(long(key)) { "Missing $key" }

internal fun parseImmichVersion(element: JsonElement): String {
    val row = element.jsonObject
    val number = listOf("major", "minor", "patch").joinToString(".") { row.requiredLong(it).toString() }
    return "v$number" + row.long("prerelease")?.let { "-rc.$it" }.orEmpty()
}

internal fun parseImmichAbout(element: JsonElement): ImmichAbout {
    val row = element.jsonObject
    return ImmichAbout(
        build = row.text("build"),
        components =
            listOf("nodejs" to "Node.js", "ffmpeg" to "FFmpeg", "exiftool" to "ExifTool", "libvips" to "libvips")
                .mapNotNull { (key, label) -> row.text(key)?.let { "$label $it" } },
    )
}

internal fun parseImmichUser(element: JsonElement): ImmichUser {
    val row = element.jsonObject
    requireNotNull(row.text("id")) { "Missing id" }
    return ImmichUser(
        name = row.text("name") ?: row.text("email") ?: "—",
        quotaSize = row.long("quotaSizeInBytes"),
        quotaUsage = row.long("quotaUsageInBytes"),
    )
}

internal fun parseImmichAssetStats(element: JsonElement): ImmichAssetStats {
    val row = element.jsonObject
    return ImmichAssetStats(row.requiredLong("images"), row.requiredLong("videos"), row.requiredLong("total"))
}

internal fun parseImmichServerStats(element: JsonElement): ImmichServerStats {
    val row = element.jsonObject
    val users =
        (row["usageByUser"] as? JsonArray).orEmpty().mapNotNull { item ->
            val user = item as? JsonObject ?: return@mapNotNull null
            val id = user.text("userId") ?: return@mapNotNull null
            ImmichUserUsage(
                id = id,
                name = user.text("userName") ?: "—",
                photos = user.long("photos") ?: 0,
                videos = user.long("videos") ?: 0,
                usage = user.long("usage") ?: 0,
            )
        }
    return ImmichServerStats(
        photos = row.requiredLong("photos"),
        videos = row.requiredLong("videos"),
        usage = row.requiredLong("usage"),
        users = users.distinctBy { it.id }.sortedByDescending { it.usage },
    )
}

internal fun parseImmichAlbums(element: JsonElement): List<ImmichAlbum> =
    element.jsonArray
        .mapNotNull { item ->
            val album = item as? JsonObject ?: return@mapNotNull null
            val id = album.text("id") ?: return@mapNotNull null
            ImmichAlbum(
                id = id,
                name = album.text("albumName") ?: "—",
                assetCount = album.long("assetCount") ?: 0,
                shared = (album["shared"] as? JsonPrimitive)?.booleanOrNull == true,
            )
        }.distinctBy { it.id }
        .sortedByDescending { it.assetCount }

@Singleton
class ImmichRepository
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
            private val apiKey: String,
        ) {
            fun get(path: String): JsonElement {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/" + path)
                        .build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("x-api-key", apiKey)
                        .get()
                        .build()
                return client.newCall(request).execute().use { response ->
                    if (!response.isSuccessful) {
                        val message =
                            when (response.code) {
                                401 -> R.string.error_invalid_credentials
                                403 -> R.string.error_forbidden
                                else -> R.string.error_network
                            }
                        throw HttpStatusException(response.code, context.getString(message))
                    }
                    json.parseToJsonElement(response.body?.string().orEmpty())
                }
            }

            /**
             * Immich answers 401 when the key itself is invalid and 403 when it only lacks a permission,
             * so [failOnInvalidKey] lets a revoked key surface as an error while a scoped one hides a panel.
             */
            fun <T> panel(
                path: String,
                failOnInvalidKey: Boolean = false,
                parse: (JsonElement) -> T,
            ): ImmichPanel<T> =
                try {
                    ImmichPanel.Available(parse(get(path)))
                } catch (e: CancellationException) {
                    throw e
                } catch (e: HttpStatusException) {
                    if (e.code == 401 && failOnInvalidKey) throw e
                    if (e.code == 401 || e.code == 403) ImmichPanel.Forbidden else ImmichPanel.Failed
                } catch (_: Exception) {
                    ImmichPanel.Failed
                }
        }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            // The version endpoint is public: only users/me proves that the server accepts the key.
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { server, _ -> verifyKey(server) }
        }

        private fun verifyKey(server: Server) {
            val response =
                try {
                    server.get("users/me")
                } catch (e: HttpStatusException) {
                    // 403 means a valid key without the user.read permission.
                    if (e.code == 403) return
                    throw e
                }
            checkNotNull(runCatching { parseImmichUser(response) }.getOrNull()) {
                context.getString(R.string.error_parsing)
            }
        }

        suspend fun getDashboard(instanceId: String): ImmichDashboardSnapshot =
            withInstance(instanceId) { server, version ->
                val about = async { server.panel("server/about", parse = ::parseImmichAbout) }
                val user = async { server.panel("users/me", failOnInvalidKey = true, parse = ::parseImmichUser) }
                val assets = async { server.panel("assets/statistics", parse = ::parseImmichAssetStats) }
                val stats = async { server.panel("server/statistics", parse = ::parseImmichServerStats) }
                val albums = async { server.panel("albums", parse = ::parseImmichAlbums) }
                ImmichDashboardSnapshot(
                    version = version,
                    about = about.await(),
                    user = user.await(),
                    assets = assets.await(),
                    server = stats.await(),
                    albums = albums.await(),
                )
            }

        suspend fun getSummary(instanceId: String): ImmichSummary =
            withInstance(instanceId) { server, version ->
                val assets =
                    async {
                        server.panel("assets/statistics", failOnInvalidKey = true, parse = ::parseImmichAssetStats)
                    }
                val stats = async { server.panel("server/statistics", parse = ::parseImmichServerStats) }
                ImmichSummary(version, assets.await().dataOrNull(), stats.await().dataOrNull()?.usage)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, String) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.IMMICH)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose version endpoint answers like an Immich server. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, String) -> T,
        ): T =
            withContext(Dispatchers.IO) {
                val key = apiKey.trim()
                require(key.isNotEmpty()) { context.getString(R.string.login_error_api_key_required) }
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
                            val response = server.get("server/version")
                            val version =
                                runCatching { parseImmichVersion(response) }.getOrNull()
                                    ?: error(context.getString(R.string.error_parsing))
                            server to version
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
