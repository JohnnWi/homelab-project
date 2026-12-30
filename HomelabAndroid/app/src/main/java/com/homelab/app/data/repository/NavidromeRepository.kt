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
import kotlinx.serialization.json.*
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import java.security.MessageDigest
import java.util.UUID
import javax.inject.Inject
import javax.inject.Singleton

sealed interface NavidromePanel<out T> {
    data class Available<T>(
        val data: T,
    ) : NavidromePanel<T>

    data object Failed : NavidromePanel<Nothing>
}

fun <T> NavidromePanel<T>.dataOrNull(): T? = (this as? NavidromePanel.Available<T>)?.data

data class NavidromeServer(
    val version: String,
    val type: String?,
    val serverVersion: String?,
)

data class NavidromeLibrary(
    val artists: Int,
    val albums: Long,
)

data class NavidromeSummary(
    val username: String,
    val artists: Int,
    val albums: Long,
)

data class NavidromeAlbum(
    val name: String,
    val artist: String?,
    val year: String?,
)

data class NavidromeEntry(
    val title: String,
    val artist: String?,
    val album: String?,
    val username: String,
    val minutesAgo: Int,
)

data class NavidromeDashboardSnapshot(
    val server: NavidromeServer,
    val library: NavidromePanel<NavidromeLibrary>,
    val songs: NavidromePanel<Long?>,
    val recent: NavidromePanel<List<NavidromeAlbum>>,
    val playing: NavidromePanel<List<NavidromeEntry>>,
)

internal class NavidromeAuthException : Exception()

private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

internal fun parseNavidromeResponse(body: String): JsonObject {
    val response =
        Json
            .parseToJsonElement(body)
            .jsonObject
            .getValue("subsonic-response")
            .jsonObject
    if (response.text("status") == "failed" && response["error"]?.jsonObject?.text("code") == "40") {
        throw NavidromeAuthException()
    }
    require(response.text("status") == "ok")
    return response
}

internal fun parseNavidromeServer(response: JsonObject) =
    NavidromeServer(
        requireNotNull(response.text("version")),
        response.text("type"),
        response.text("serverVersion"),
    )

internal fun parseNavidromeLibrary(response: JsonObject): NavidromeLibrary {
    val artists =
        response
            .getValue("artists")
            .jsonObject["index"]
            ?.jsonArray
            .orEmpty()
            .flatMap { it.jsonObject["artist"]?.jsonArray.orEmpty() }
    return NavidromeLibrary(
        artists.size,
        artists.sumOf {
            it.jsonObject
                .getValue("albumCount")
                .jsonPrimitive.long
        },
    )
}

internal fun parseNavidromeAlbums(response: JsonObject) =
    response.getValue("albumList2").jsonObject["album"]?.jsonArray.orEmpty().map {
        val album = it.jsonObject
        NavidromeAlbum(requireNotNull(album.text("name")), album.text("artist"), album.text("year"))
    }

internal fun parseNavidromePlaying(response: JsonObject) =
    response["nowPlaying"]?.jsonObject?.get("entry")?.jsonArray.orEmpty().map {
        val entry = it.jsonObject
        NavidromeEntry(
            requireNotNull(entry.text("title")),
            entry.text("artist"),
            entry.text("album"),
            requireNotNull(entry.text("username")),
            entry.getValue("minutesAgo").jsonPrimitive.int,
        )
    }

internal fun parseNavidromeSongs(response: JsonObject): Long? =
    (response["searchResult3"] as? JsonObject)?.text("totalHits")?.toLongOrNull()?.takeIf { it >= 0 }

@Singleton
class NavidromeRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        @param:ApplicationContext private val context: Context,
    ) {
        private class Server(
            val client: OkHttpClient,
            val root: HttpUrl,
            val username: String,
            val password: String,
        ) {
            fun request(
                method: String,
                vararg params: Pair<String, String>,
            ): JsonObject {
                val salt = UUID.randomUUID().toString().replace("-", "")
                val token =
                    MessageDigest
                        .getInstance("MD5")
                        .digest((password + salt).toByteArray())
                        .joinToString("") { "%02x".format(it) }
                val url =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/rest/$method.view")
                        .addQueryParameter("u", username)
                        .addQueryParameter("t", token)
                        .addQueryParameter("s", salt)
                        .addQueryParameter("v", "1.16.1")
                        .addQueryParameter("c", "HomelabDashboard")
                        .addQueryParameter("f", "json")
                        .apply { params.forEach { (key, value) -> addQueryParameter(key, value) } }
                        .build()
                return client.newCall(Request.Builder().url(url).build()).execute().use {
                    check(it.isSuccessful)
                    parseNavidromeResponse(it.body?.string().orEmpty())
                }
            }
        }

        private fun <T> panel(read: () -> T): NavidromePanel<T> =
            try {
                NavidromePanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: NavidromeAuthException) {
                throw e
            } catch (_: Exception) {
                NavidromePanel.Failed
            }

        suspend fun authenticate(
            url: String,
            username: String,
            password: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, username, password, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String) =
            withInstance(instanceId) { server, info ->
                val library = async { panel { parseNavidromeLibrary(server.request("getArtists")) } }
                val albums = async { panel { parseNavidromeAlbums(server.request("getAlbumList2", "type" to "newest", "size" to "10")) } }
                val songs =
                    async {
                        panel {
                            parseNavidromeSongs(
                                server.request(
                                    "search3",
                                    "query" to "",
                                    "artistCount" to "0",
                                    "albumCount" to "0",
                                    "songCount" to "0",
                                ),
                            )
                        }
                    }
                val playing = panel { parseNavidromePlaying(server.request("getNowPlaying")) }
                NavidromeDashboardSnapshot(info, library.await(), songs.await(), albums.await(), playing)
            }

        suspend fun getSummary(instanceId: String) =
            withInstance(instanceId) { server, _ ->
                val library = parseNavidromeLibrary(server.request("getArtists"))
                NavidromeSummary(server.username, library.artists, library.albums)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, NavidromeServer) -> T,
        ): T {
            val instance = instances.getInstance(instanceId)
            check(
                instance != null && instance.type == ServiceType.NAVIDROME && instance.url.isNotBlank() &&
                    !instance.username.isNullOrBlank() && !instance.password.isNullOrBlank(),
            ) {
                context.getString(R.string.navidrome_missing)
            }
            return withServer(instance.url, instance.username, instance.password, instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        private suspend fun <T> withServer(
            url: String,
            username: String,
            password: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server, NavidromeServer) -> T,
        ): T =
            try {
                withContext(Dispatchers.IO) {
                    // Keep TLS settings but isolate signed URLs from logging and automatic fallback.
                    val client =
                        tls
                            .forAllowSelfSigned(allowSelfSigned)
                            .newBuilder()
                            .followRedirects(false)
                            .apply {
                                interceptors().clear()
                                networkInterceptors().clear()
                            }.build()
                    for (base in listOfNotNull(url, fallback).filter { it.isNotBlank() }.distinct()) {
                        val (server, info) =
                            try {
                                val root = (if ("://" in base) base else "https://$base").toHttpUrl()
                                val connection = Server(client, root, username, password)
                                connection to parseNavidromeServer(connection.request("ping"))
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: NavidromeAuthException) {
                                throw e
                            } catch (_: Exception) {
                                continue
                            }
                        return@withContext read(server, info)
                    }
                    throw java.io.IOException()
                }
            } catch (e: CancellationException) {
                throw e
            } catch (_: NavidromeAuthException) {
                error(context.getString(R.string.error_invalid_credentials))
            } catch (_: Exception) {
                // Never propagate transport messages containing a signed URL to ErrorHandler.
                error(context.getString(R.string.error_network))
            }
    }
