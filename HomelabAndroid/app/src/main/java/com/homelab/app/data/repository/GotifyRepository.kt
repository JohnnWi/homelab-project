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
sealed interface GotifyPanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : GotifyPanel<T>

    data object Forbidden : GotifyPanel<Nothing>

    data object Failed : GotifyPanel<Nothing>
}

fun <T> GotifyPanel<T>.dataOrNull(): T? = (this as? GotifyPanel.Available<T>)?.data

data class GotifyApplication(
    val id: Long,
    val name: String,
    val description: String,
    val defaultPriority: Long?,
)

data class GotifyClient(
    val id: Long,
    val name: String,
    val lastUsed: Instant?,
)

data class GotifyMessage(
    val id: Long,
    val application: String,
    val title: String,
    val body: String,
    val priority: Long?,
    val date: Instant?,
)

data class GotifyServer(
    val version: String,
    val health: String,
    val database: String,
    val user: String,
)

data class GotifySummary(
    val version: String,
    val applications: Int,
    val messages: Int,
)

data class GotifyDashboardSnapshot(
    val server: GotifyPanel<GotifyServer>,
    val applications: GotifyPanel<List<GotifyApplication>>,
    val clients: GotifyPanel<List<GotifyClient>>,
    val messages: GotifyPanel<List<GotifyMessage>>,
)

private const val MESSAGE_LIMIT = 25

private fun JsonObject.string(key: String) = (get(key) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull

private fun JsonObject.text(key: String) = requireNotNull(string(key))

private fun JsonObject.id(key: String = "id") = getValue(key).jsonPrimitive.long

private fun JsonObject.priority(key: String) = (get(key) as? JsonPrimitive)?.longOrNull

private fun JsonObject.instant(key: String) =
    string(key)?.let {
        runCatching { Instant.parse(it) }.getOrNull()
    }

internal fun parseGotifyUsername(response: JsonElement) = response.jsonObject.text("name").also { require(it.isNotBlank()) }

internal fun parseGotifyApplications(response: JsonElement) =
    response.jsonArray.map {
        with(it.jsonObject) {
            GotifyApplication(id(), text("name"), string("description").orEmpty(), priority("defaultPriority"))
        }
    }

internal fun parseGotifyClients(response: JsonElement) =
    response.jsonArray.map {
        with(it.jsonObject) { GotifyClient(id(), text("name"), instant("lastUsed")) }
    }

internal fun parseGotifyMessages(
    response: JsonElement,
    apps: List<GotifyApplication>,
): List<GotifyMessage> {
    val names = apps.associate { it.id to it.name }
    return response.jsonObject.getValue("messages").jsonArray.take(MESSAGE_LIMIT).map {
        with(it.jsonObject) {
            val app = id("appid")
            GotifyMessage(
                id(),
                names[app] ?: app.toString(),
                string("title").orEmpty(),
                text("message"),
                priority("priority"),
                instant("date"),
            )
        }
    }
}

@Singleton
class GotifyRepository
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
                        .encodedPath(root.encodedPath.trimEnd('/') + "/" + path)
                        .apply { if (path == "message") addQueryParameter("limit", MESSAGE_LIMIT.toString()) }
                        .build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("X-Gotify-Key", token)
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

        private fun <T> panel(read: () -> T): GotifyPanel<T> =
            try {
                GotifyPanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) GotifyPanel.Forbidden else GotifyPanel.Failed
            } catch (_: Exception) {
                GotifyPanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _, _ -> }
        }

        suspend fun getDashboard(instanceId: String): GotifyDashboardSnapshot =
            withInstance(instanceId) { server, user ->
                val status =
                    async {
                        panel {
                            val version = server.request("version").jsonObject.text("version")
                            val health = server.request("health").jsonObject
                            GotifyServer(version, health.text("health"), health.text("database"), user)
                        }
                    }
                val clients = async { panel { parseGotifyClients(server.request("client")) } }
                val messages = async { panel { server.request("message") } }
                val apps = panel { parseGotifyApplications(server.request("application")) }
                val page =
                    when (val result = messages.await()) {
                        is GotifyPanel.Available -> panel { parseGotifyMessages(result.data, apps.dataOrNull().orEmpty()) }
                        GotifyPanel.Forbidden -> GotifyPanel.Forbidden
                        GotifyPanel.Failed -> GotifyPanel.Failed
                    }
                GotifyDashboardSnapshot(status.await(), apps, clients.await(), page)
            }

        suspend fun getSummary(instanceId: String): GotifySummary =
            withInstance(instanceId) { server, _ ->
                val version = async { server.request("version").jsonObject.text("version") }
                val apps = async { server.request("application").jsonArray.size }
                val messages =
                    server
                        .request("message")
                        .jsonObject
                        .getValue("messages")
                        .jsonArray.size
                GotifySummary(version.await(), apps.await(), messages)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server, String) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.GOTIFY)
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
                            val response = server.request("current/user")
                            val info =
                                runCatching { parseGotifyUsername(response) }.getOrNull()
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
