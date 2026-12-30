package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import javax.inject.Inject
import javax.inject.Singleton

data class HomeAssistantEntity(
    val id: String,
    val name: String,
    val state: String,
    val changed: String?,
) {
    val domain = id.substringBefore('.')
}

data class HomeAssistantDashboardSnapshot(
    val name: String,
    val version: String,
    val zone: String,
    val units: List<String>,
    val componentCount: Int?,
    val entities: List<HomeAssistantEntity>,
)

private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

internal fun parseHomeAssistantStates(states: JsonArray) =
    states.mapNotNull { element ->
        val row = element as? JsonObject ?: return@mapNotNull null
        val id = row.text("entity_id") ?: return@mapNotNull null
        if (id.indexOf('.') !in 1 until id.lastIndex) return@mapNotNull null
        val attributes = row["attributes"] as? JsonObject
        val state = row.text("state") ?: "—"
        val unit = attributes?.text("unit_of_measurement")?.takeIf { state != "unavailable" && state != "unknown" }
        HomeAssistantEntity(
            id,
            attributes?.text("friendly_name") ?: id,
            listOfNotNull(state, unit).joinToString(" "),
            row.text("last_changed"),
        )
    }

@Singleton
class HomeAssistantRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        private val json: Json,
        @param:ApplicationContext private val context: Context,
    ) {
        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) {
                check((get("") as? JsonObject)?.text("message") == "API running.") {
                    context.getString(R.string.error_parsing)
                }
            }
        }

        suspend fun getDashboard(instanceId: String): HomeAssistantDashboardSnapshot {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.HOME_ASSISTANT)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned) {
                val config = get("config") as? JsonObject ?: error(context.getString(R.string.error_parsing))
                val states = get("states") as? JsonArray ?: error(context.getString(R.string.error_parsing))
                val unitSystem = config["unit_system"] as? JsonObject
                HomeAssistantDashboardSnapshot(
                    config.text("location_name") ?: context.getString(R.string.service_home_assistant),
                    config.text("version") ?: "—",
                    config.text("time_zone") ?: "—",
                    listOf("temperature", "length", "mass", "volume").mapNotNull { unitSystem?.text(it) },
                    (config["components"] as? JsonArray)?.size,
                    parseHomeAssistantStates(states),
                )
            }
        }

        suspend fun callService(
            instanceId: String,
            domain: String,
            service: String,
            entityId: String,
        ) {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.HOME_ASSISTANT)
            withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, write = true) {
                post("services/$domain/$service", buildJsonObject { put("entity_id", entityId) })
            }
        }

        private inner class Server(
            private val root: HttpUrl,
            private val token: String,
            private val client: OkHttpClient,
        ) {
            private fun request(path: String): Request.Builder {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/" + path)
                        .build()
                return Request.Builder().url(endpoint).header("Authorization", "Bearer ${token.trim()}")
            }

            suspend fun get(path: String): JsonElement {
                currentCoroutineContext().ensureActive()
                return client.newCall(request(path).get().build()).execute().use { response ->
                    if (response.code == 401 || response.code == 403) {
                        error(context.getString(R.string.error_invalid_credentials))
                    }
                    check(response.isSuccessful) { context.getString(R.string.error_network) }
                    json.parseToJsonElement(response.body?.string().orEmpty())
                }
            }

            suspend fun post(
                path: String,
                jsonBody: JsonObject,
            ) {
                currentCoroutineContext().ensureActive()
                val body = jsonBody.toString().toRequestBody("application/json".toMediaType())
                client.newCall(request(path).post(body).build()).execute().use { response ->
                    check(response.isSuccessful) {
                        val message =
                            runCatching {
                                (json.parseToJsonElement(response.body?.string().orEmpty()) as? JsonObject)?.text("message")
                            }.getOrNull() ?: response.message
                        "HTTP ${response.code} $message".trim()
                    }
                }
            }
        }

        private suspend fun <T> withServer(
            url: String,
            token: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            write: Boolean = false,
            block: suspend Server.() -> T,
        ): T =
            withContext(Dispatchers.IO) {
                require(token.isNotBlank()) { context.getString(R.string.ha_token_required) }
                val client =
                    tls
                        .forAllowSelfSigned(allowSelfSigned)
                        .newBuilder()
                        .followRedirects(false)
                        .apply { if (write) retryOnConnectionFailure(false) }
                        .build()
                var failure: Exception? = null
                for (base in listOfNotNull(url, fallback).map { it.trim() }.filter { it.isNotBlank() }.distinct()) {
                    try {
                        val root = (if ("://" in base) base else "https://$base").toHttpUrl()
                        return@withContext Server(root, token, client).block()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        // Only retry writes when the connection failed before sending the command.
                        if (write && e !is java.net.ConnectException && e !is java.net.UnknownHostException) throw e
                        failure = e
                    }
                }
                throw failure ?: IllegalArgumentException(context.getString(R.string.login_error_url_required))
            }
    }
