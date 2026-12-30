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
import okhttp3.RequestBody.Companion.toRequestBody
import javax.inject.Inject
import javax.inject.Singleton

/** Result of a single endpoint: each panel succeeds or fails on its own. */
sealed interface JellyfinPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : JellyfinPanel<T>

    data object Forbidden : JellyfinPanel<Nothing>

    data object Failed : JellyfinPanel<Nothing>
}

fun <T> JellyfinPanel<T>.dataOrNull(): T? = (this as? JellyfinPanel.Available<T>)?.data

/** [operatingSystem] is null on recent servers, which no longer fill the field. */
data class JellyfinServerInfo(
    val id: String,
    val name: String?,
    val version: String?,
    val operatingSystem: String?,
)

/** Each count is null when the server version does not report it. */
data class JellyfinCounts(
    val movies: Long?,
    val series: Long?,
    val episodes: Long?,
    val artists: Long?,
    val albums: Long?,
    val songs: Long?,
    val books: Long?,
)

/** [collectionType] is null for libraries with mixed content. */
data class JellyfinLibrary(
    val id: String,
    val name: String,
    val collectionType: String?,
)

data class JellyfinNowPlaying(
    val title: String,
    val seriesName: String?,
)

/** [nowPlaying] is null when the session is idle. */
data class JellyfinSession(
    val id: String,
    val userName: String?,
    val client: String?,
    val deviceName: String?,
    val nowPlaying: JellyfinNowPlaying?,
    val isPaused: Boolean,
    val lastActivity: String?,
)

data class JellyfinDashboardSnapshot(
    val info: JellyfinServerInfo,
    val counts: JellyfinPanel<JellyfinCounts>,
    val libraries: JellyfinPanel<List<JellyfinLibrary>>,
    val sessions: JellyfinPanel<List<JellyfinSession>>,
)

data class JellyfinSummary(
    val info: JellyfinServerInfo,
    val counts: JellyfinCounts?,
)

private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

private fun JsonObject.long(key: String) = (get(key) as? JsonPrimitive)?.longOrNull

internal fun parseJellyfinServerInfo(element: JsonElement): JellyfinServerInfo {
    val row = element.jsonObject
    return JellyfinServerInfo(
        id = requireNotNull(row.text("Id")) { "Missing Id" },
        name = row.text("ServerName"),
        version = row.text("Version"),
        operatingSystem = row.text("OperatingSystem"),
    )
}

internal fun parseJellyfinCounts(element: JsonElement): JellyfinCounts {
    val row = element.jsonObject
    return JellyfinCounts(
        movies = row.long("MovieCount"),
        series = row.long("SeriesCount"),
        episodes = row.long("EpisodeCount"),
        artists = row.long("ArtistCount"),
        albums = row.long("AlbumCount"),
        songs = row.long("SongCount"),
        books = row.long("BookCount"),
    )
}

internal fun parseJellyfinLibraries(element: JsonElement): List<JellyfinLibrary> {
    val items = requireNotNull(element.jsonObject["Items"] as? JsonArray) { "Missing Items" }
    return items
        .mapNotNull { item ->
            val library = item as? JsonObject ?: return@mapNotNull null
            val id = library.text("Id") ?: return@mapNotNull null
            JellyfinLibrary(
                id = id,
                name = library.text("Name") ?: "—",
                collectionType = library.text("CollectionType")?.lowercase(),
            )
        }.distinctBy { it.id }
}

/** Sessions that are playing something come first, then the most recently active ones. */
internal fun parseJellyfinSessions(element: JsonElement): List<JellyfinSession> =
    element.jsonArray
        .mapNotNull { item ->
            val session = item as? JsonObject ?: return@mapNotNull null
            val id = session.text("Id") ?: return@mapNotNull null
            JellyfinSession(
                id = id,
                userName = session.text("UserName"),
                client = session.text("Client"),
                deviceName = session.text("DeviceName"),
                nowPlaying =
                    (session["NowPlayingItem"] as? JsonObject)?.let { playing ->
                        JellyfinNowPlaying(title = playing.text("Name") ?: "—", seriesName = playing.text("SeriesName"))
                    },
                isPaused = ((session["PlayState"] as? JsonObject)?.get("IsPaused") as? JsonPrimitive)?.booleanOrNull == true,
                lastActivity = session.text("LastActivityDate"),
            )
        }.distinctBy { it.id }
        // Activity dates are ISO 8601 in UTC, so their text order is also the chronological one.
        .sortedWith(compareByDescending<JellyfinSession> { it.nowPlaying != null }.thenByDescending { it.lastActivity.orEmpty() })

internal enum class JellyfinCommand {
    Pause,
    Unpause,
    Stop,
    Refresh,
    ;

    fun path(sessionId: String? = null): String {
        if (this == Refresh) return "Library/Refresh"
        require(!sessionId.isNullOrBlank() && sessionId != "." && sessionId != "..")
        val segment =
            HttpUrl
                .Builder()
                .scheme("https")
                .host("localhost")
                .addPathSegment(sessionId)
                .build()
                .encodedPath
        return "Sessions$segment/Playing/$name"
    }
}

internal fun jellyfinActionSucceeded(code: Int) = code == 200 || code == 204

@Singleton
class JellyfinRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        private val json: Json,
        @param:ApplicationContext private val context: Context,
    ) {
        internal class HttpStatusException(
            val code: Int,
            message: String,
        ) : IllegalStateException(message)

        private inner class Server(
            private val client: OkHttpClient,
            private val root: HttpUrl,
            private val apiKey: String,
        ) {
            private fun request(path: String): Request.Builder {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/" + path)
                        .build()
                return Request
                    .Builder()
                    .url(endpoint)
                    .header("X-Emby-Token", apiKey)
                    .header("Accept", "application/json")
            }

            fun post(path: String) {
                val request = request(path).post(ByteArray(0).toRequestBody()).build()
                client.newCall(request).execute().use { response ->
                    if (!jellyfinActionSucceeded(response.code)) {
                        val message =
                            when (response.code) {
                                403 -> context.getString(R.string.jellyfin_action_forbidden)
                                401 -> context.getString(R.string.error_invalid_credentials)
                                else -> context.getString(R.string.jellyfin_action_failed, response.code)
                            }
                        throw HttpStatusException(response.code, message)
                    }
                }
            }

            fun get(path: String): JsonElement {
                val request = request(path).get().build()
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

            fun <T> panel(
                path: String,
                parse: (JsonElement) -> T,
            ): JellyfinPanel<T> =
                try {
                    JellyfinPanel.Available(parse(get(path)))
                } catch (e: CancellationException) {
                    throw e
                } catch (e: HttpStatusException) {
                    if (e.code == 401 || e.code == 403) JellyfinPanel.Forbidden else JellyfinPanel.Failed
                } catch (_: Exception) {
                    JellyfinPanel.Failed
                }
        }

        suspend fun pauseSession(
            instanceId: String,
            sessionId: String,
        ) = withInstance(instanceId) { server, _ -> server.post(JellyfinCommand.Pause.path(sessionId)) }

        suspend fun resumeSession(
            instanceId: String,
            sessionId: String,
        ) = withInstance(instanceId) { server, _ -> server.post(JellyfinCommand.Unpause.path(sessionId)) }

        suspend fun stopSession(
            instanceId: String,
            sessionId: String,
        ) = withInstance(instanceId) { server, _ -> server.post(JellyfinCommand.Stop.path(sessionId)) }

        suspend fun refreshLibrary(instanceId: String) =
            withInstance(instanceId) { server, _ -> server.post(JellyfinCommand.Refresh.path()) }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String): JellyfinDashboardSnapshot =
            withInstance(instanceId) { server, info ->
                val counts = async { server.panel("Items/Counts", ::parseJellyfinCounts) }
                val libraries = async { server.panel("Library/MediaFolders", ::parseJellyfinLibraries) }
                val sessions = async { server.panel("Sessions", ::parseJellyfinSessions) }
                JellyfinDashboardSnapshot(
                    info = info,
                    counts = counts.await(),
                    libraries = libraries.await(),
                    sessions = sessions.await(),
                )
            }

        suspend fun getSummary(instanceId: String): JellyfinSummary =
            withInstance(instanceId) { server, info ->
                JellyfinSummary(info, server.panel("Items/Counts", ::parseJellyfinCounts).dataOrNull())
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, JellyfinServerInfo) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.JELLYFIN)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose system information endpoint, which requires a valid key, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, JellyfinServerInfo) -> T,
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
                            val response = server.get("System/Info")
                            val info =
                                runCatching { parseJellyfinServerInfo(response) }.getOrNull()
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
