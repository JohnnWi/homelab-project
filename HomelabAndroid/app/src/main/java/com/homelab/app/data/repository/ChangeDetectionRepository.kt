package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.*
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton

@Serializable
data class ChangeDetectionInfo(
    val version: String,
    @SerialName("watch_count") val watchCount: Int? = null,
    @SerialName("queue_size") val queueSize: Int? = null,
)

@Serializable
data class ChangeDetectionWatch(
    val url: String,
    val title: String? = null,
    @SerialName("last_checked") val lastChecked: Long? = null,
    @SerialName("last_changed") val lastChanged: Long? = null,
    @SerialName("last_error") private val error: JsonElement? = null,
    val paused: Boolean = false,
    val muted: Boolean = false,
    val tags: List<String> = emptyList(),
) {
    val displayTitle get() = title?.takeIf { it.isNotBlank() } ?: url
    val hasError get() = (error as? JsonPrimitive)?.let { it.isString && it.content.isNotBlank() } == true
}

private val parser =
    Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
    }

internal fun parseChangeDetectionWatches(body: String) =
    buildMap {
        for ((id, item) in parser.parseToJsonElement(body).jsonObject) {
            if (id.isBlank() || id == "." || id == ".." || item !is JsonObject) continue
            try {
                val watch = parser.decodeFromJsonElement<ChangeDetectionWatch>(item)
                if (watch.url.isNotBlank()) put(id, watch)
            } catch (_: SerializationException) {
                // A malformed entry must not hide the other watches.
            }
        }
    }

data class ChangeDetectionDashboardSnapshot(
    val source: String,
    val info: ChangeDetectionInfo,
    val watches: Map<String, ChangeDetectionWatch>,
) {
    val count get() = info.watchCount ?: watches.size
    val errorCount get() = watches.values.count { it.hasError }
}

// OkHttp can follow up a 503 with Retry-After: 0 even with connection retries off.
internal fun OkHttpClient.singleChangeDetectionWrite(): OkHttpClient {
    val sent = AtomicBoolean()
    return newBuilder()
        .retryOnConnectionFailure(false)
        .followRedirects(false)
        .addNetworkInterceptor { chain ->
            if (!sent.compareAndSet(false, true)) throw IOException()
            chain.proceed(chain.request())
        }.build()
}

@Singleton
class ChangeDetectionRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        @param:ApplicationContext private val context: Context,
    ) {
        private class AuthError(
            message: String,
        ) : IllegalStateException(message)

        private inner class Server(
            val base: String,
            key: String,
            allowSelfSigned: Boolean,
        ) {
            private val root = (if ("://" in base) base else "https://$base").toHttpUrl()
            private val client =
                tls
                    .forAllowSelfSigned(allowSelfSigned)
                    .newBuilder()
                    // Handle fallback here, outside the shared interceptor chain.
                    .apply { interceptors().clear() }
                    .followRedirects(false)
                    .cache(null)
                    .build()
            private val token =
                key.trim().also {
                    require(it.isNotEmpty() && it.all { c -> c.code in 33..126 }) {
                        context.getString(R.string.login_error_api_key_required)
                    }
                }

            private fun request(path: String) =
                Request
                    .Builder()
                    .url(
                        root
                            .newBuilder()
                            .query(null)
                            .fragment(null)
                            .encodedPath(root.encodedPath.trimEnd('/') + "/api/v1/" + path)
                            .build(),
                    ).header("x-api-key", token)
                    .header("Accept", "application/json")

            private fun execute(
                request: Request,
                write: Boolean,
            ): String {
                val http = if (write) client.singleChangeDetectionWrite() else client
                return http.newCall(request).execute().use { response ->
                    when (response.code) {
                        401, 403 -> throw AuthError(context.getString(R.string.error_invalid_credentials))
                        in 500..599 -> error(context.getString(R.string.error_server))
                    }
                    check(if (write) response.isSuccessful else response.code == 200) {
                        context.getString(R.string.error_network)
                    }
                    if (write) "" else response.body?.string().orEmpty()
                }
            }

            fun info() = parser.decodeFromString<ChangeDetectionInfo>(execute(request("systeminfo").build(), false))

            fun dashboard() =
                ChangeDetectionDashboardSnapshot(
                    base,
                    info(),
                    parseChangeDetectionWatches(execute(request("watch").build(), false)),
                )

            fun write(
                id: String,
                paused: Boolean?,
            ) {
                val watch = request("watch").build()
                val url = watch.url.newBuilder().addPathSegment(id)
                val action = watch.newBuilder()
                if (paused == null) {
                    url.addQueryParameter("recheck", "1")
                } else {
                    action.put(buildJsonObject { put("paused", paused) }.toString().toRequestBody("application/json".toMediaType()))
                }
                execute(action.url(url.build()).build(), write = true)
            }
        }

        private suspend fun <T> read(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
            block: Server.() -> T,
        ): T =
            withContext(Dispatchers.IO) {
                var failure: Exception? = null
                for (base in listOfNotNull(url, fallbackUrl).map { it.trim() }.filter { it.isNotEmpty() }.distinct()) {
                    try {
                        return@withContext Server(base, apiKey, allowSelfSigned).block()
                    } catch (e: Exception) {
                        if (e is AuthError || e is CancellationException) throw e
                        failure = e
                    }
                }
                throw failure ?: IllegalArgumentException(context.getString(R.string.login_error_url_required))
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            read(url, apiKey, fallbackUrl, allowSelfSigned) { info() }
        }

        private suspend fun instance(id: String) =
            requireNotNull(instances.getInstance(id))
                .also { require(it.type == ServiceType.CHANGEDETECTION) }

        suspend fun getSummary(instanceId: String) = getDashboard(instanceId)

        suspend fun getDashboard(instanceId: String) =
            instance(instanceId).run {
                read(url, apiKey.orEmpty(), fallbackUrl, allowSelfSigned) { dashboard() }
            }

        suspend fun recheck(
            instanceId: String,
            data: ChangeDetectionDashboardSnapshot,
            id: String,
        ) {
            require(!data.watches.getValue(id).paused)
            write(instanceId, data.source, id, null)
        }

        suspend fun togglePause(
            instanceId: String,
            data: ChangeDetectionDashboardSnapshot,
            id: String,
        ) {
            write(instanceId, data.source, id, !data.watches.getValue(id).paused)
        }

        private suspend fun write(
            instanceId: String,
            source: String,
            id: String,
            paused: Boolean?,
        ) = withContext(Dispatchers.IO) {
            val current = instance(instanceId)
            require(source == current.url.trim() || source == current.fallbackUrl?.trim())
            Server(source, current.apiKey.orEmpty(), current.allowSelfSigned).write(id, paused)
        }
    }
