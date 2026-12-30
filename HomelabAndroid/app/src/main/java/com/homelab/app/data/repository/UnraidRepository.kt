package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import javax.inject.Inject
import javax.inject.Singleton

@Serializable
private data class GraphError(
    val message: String,
    val path: JsonArray? = null,
)

@Serializable
private data class UnraidResponse(
    val data: JsonObject? = null,
    val errors: List<GraphError> = emptyList(),
)

@Serializable
data class UnraidCapacity(
    val kilobytes: Kilobytes? = null,
) {
    @Serializable
    data class Kilobytes(
        val free: String?,
        val used: String?,
        val total: String?,
    )
}

fun String?.unraidBytes(): Double? = this?.toDoubleOrNull()?.times(1024.0)?.takeIf { it.isFinite() && it >= 0 }

@Serializable
data class UnraidDisk(
    val name: String?,
    val device: String?,
    val size: JsonPrimitive?,
    val status: String?,
    val temp: Int?,
    val numErrors: JsonPrimitive?,
    val type: String,
)

@Serializable
data class UnraidParityCheck(
    val status: String,
    val progress: Int? = null,
    val errors: Int? = null,
    val running: Boolean,
    val paused: Boolean,
)

@Serializable
data class UnraidArray(
    val parityCheckStatus: UnraidParityCheck? = null,
    val state: String?,
    val capacity: UnraidCapacity?,
    val parities: List<UnraidDisk>? = null,
    val disks: List<UnraidDisk>? = null,
    val caches: List<UnraidDisk>? = null,
)

@Serializable
data class UnraidContainer(
    val id: String,
    val names: List<String> = emptyList(),
    val state: String,
    val image: String? = null,
    val status: String? = null,
) {
    val displayName: String? get() = names.firstOrNull()?.trimStart('/')?.takeIf { it.isNotBlank() }
}

@Serializable
data class UnraidVm(
    val id: String,
    val name: String?,
    val state: String,
)

@Serializable
data class UnraidInfo(
    val os: Os?,
    val cpu: Cpu?,
    val memory: Memory?,
) {
    @Serializable
    data class Os(
        val hostname: String?,
        val platform: String?,
        val distro: String?,
        val release: String?,
    )

    @Serializable
    data class Cpu(
        val brand: String?,
        val cores: Int?,
    )

    @Serializable
    data class Memory(
        val layout: List<Module>,
    )

    @Serializable
    data class Module(
        val size: JsonPrimitive,
    )
}

data class UnraidDashboardSnapshot(
    val array: UnraidArray?,
    val containers: List<UnraidContainer>?,
    val domains: List<UnraidVm>?,
    val info: UnraidInfo?,
)

private const val LOGIN = "{ info { os { hostname } } }"
private const val INFO = "{ info { os { hostname platform distro release } cpu { brand cores } memory { layout { size } } } }"
private const val ARRAY = "{ array { state capacity { kilobytes { free used total } } } }"
private const val STORAGE = """
    { array {
        state capacity { kilobytes { free used total } }
        parityCheckStatus { status progress errors running paused }
        parities { ...disk } disks { ...disk } caches { ...disk }
    } }
    fragment disk on ArrayDisk { name device size status temp numErrors type }
"""
private const val DOCKER = "{ docker { containers { id names image state status } } }"
private const val COUNTS = "{ docker { containers { id state } } }"
private const val VMS = "{ vms { domains { id name state } } }"

@Singleton
class UnraidRepository
    @Inject
    constructor(
        private val serviceInstancesRepository: ServiceInstancesRepository,
        private val tlsClientSelector: TlsClientSelector,
        json: Json,
        @param:ApplicationContext private val context: Context,
    ) {
        private val codec = Json(json) { ignoreUnknownKeys = true }

        private inner class Session(
            url: String,
            fallback: String?,
            key: String,
            allowSelfSigned: Boolean,
        ) {
            private val bases = listOfNotNull(url, fallback).map { it.trim() }.filter { it.isNotBlank() }.distinct()
            private val client =
                tlsClientSelector
                    .forAllowSelfSigned(allowSelfSigned)
                    .newBuilder()
                    .followRedirects(false)
                    .build()
            private val apiKey = key.trim()

            init {
                require(apiKey.isNotEmpty()) { context.getString(R.string.login_error_api_key_required) }
                require(bases.isNotEmpty()) { context.getString(R.string.login_error_url_required) }
            }

            suspend fun query(document: String) = execute(document, null)

            suspend fun mutation(
                document: String,
                variables: JsonObject = buildJsonObject {},
            ) = execute(document, variables)

            private suspend fun execute(
                document: String,
                variables: JsonObject?,
            ): JsonObject =
                withContext(Dispatchers.IO) {
                    val writing = variables != null
                    val payload =
                        buildJsonObject {
                            put("query", document)
                            put("variables", variables ?: buildJsonObject {})
                        }.toString().toRequestBody("application/json".toMediaType())
                    var failure: Exception? = null
                    for (base in bases) {
                        try {
                            val root = (if ("://" in base) base else "https://$base").toHttpUrl()
                            require(root.isHttps) { context.getString(R.string.login_hint_unraid) }
                            val endpoint =
                                root
                                    .newBuilder()
                                    .query(null)
                                    .fragment(null)
                                    .encodedPath(root.encodedPath.trimEnd('/') + "/graphql")
                                    .build()
                            val request =
                                Request
                                    .Builder()
                                    .url(endpoint)
                                    .header("x-api-key", apiKey)
                                    .post(payload)
                                    .build()
                            val result =
                                client.newCall(request).execute().use {
                                    if (writing && it.code == 403) error(context.getString(R.string.unraid_permission))
                                    if (it.code == 401 || it.code == 403) error(context.getString(R.string.error_invalid_credentials))
                                    if (writing && !it.isSuccessful) error("HTTP ${it.code} ${it.message}")
                                    check(it.isSuccessful) { context.getString(R.string.error_network) }
                                    codec.decodeFromString<UnraidResponse>(it.body?.string().orEmpty())
                                }
                            if (writing && result.errors.isNotEmpty()) {
                                val message = result.errors.joinToString { it.message }
                                if (Regex(
                                        "forbidden|permission|access denied|unauthorized|UPDATE_ANY",
                                        RegexOption.IGNORE_CASE,
                                    ).containsMatchIn(message)
                                ) {
                                    error(context.getString(R.string.unraid_permission))
                                }
                                error(message.ifBlank { context.getString(R.string.unraid_unavailable) })
                            }
                            if (document == LOGIN && result.errors.isNotEmpty()) {
                                error(context.getString(R.string.error_invalid_credentials))
                            }
                            // Each operation has one root. Retain usable siblings of a failed nested field.
                            val data = result.data
                            if (data != null && data.values.any { it is JsonObject }) return@withContext data
                            error(
                                context.getString(
                                    if (document ==
                                        LOGIN
                                    ) {
                                        R.string.error_invalid_credentials
                                    } else {
                                        R.string.unraid_unavailable
                                    },
                                ),
                            )
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            // Only try the fallback if the command could not reach the server.
                            if (writing && e !is java.net.ConnectException && e !is java.net.UnknownHostException) throw e
                            failure = e
                        }
                    }
                    throw checkNotNull(failure)
                }

            suspend inline fun <reified T> panel(
                document: String,
                root: String,
                field: String? = null,
            ): T? {
                return try {
                    val node = query(document)[root] ?: return null
                    val value = if (field == null) node else node.jsonObject[field] ?: return null
                    codec.decodeFromJsonElement<T?>(value)
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) {
                    null
                }
            }
        }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            val data = Session(url, fallbackUrl, apiKey, allowSelfSigned).query(LOGIN)
            val os = (data["info"] as? JsonObject)?.get("os") as? JsonObject
            require((os?.get("hostname") as? JsonPrimitive)?.isString == true) {
                context.getString(R.string.error_invalid_credentials)
            }
        }

        suspend fun getSummary(instanceId: String) = load(instanceId, false)

        suspend fun getDashboard(instanceId: String) = load(instanceId, true)

        private suspend fun session(instanceId: String): Session {
            val instance = requireNotNull(serviceInstancesRepository.getInstance(instanceId))
            require(instance.type == ServiceType.UNRAID)
            return Session(instance.url, instance.fallbackUrl, instance.apiKey.orEmpty(), instance.allowSelfSigned)
        }

        suspend fun containerAction(
            instanceId: String,
            id: String,
            action: String,
        ) {
            require(action in setOf("start", "stop", "pause", "unpause", "restart"))
            val session = session(instanceId)
            val variables = buildJsonObject { put("id", id) }

            suspend fun send(command: String) {
                val data =
                    session.mutation(
                        "mutation(\$id: PrefixedID!) { docker { $command(id: \$id) { id } } }",
                        variables,
                    )
                check(data["docker"]?.jsonObject?.get(command) is JsonObject) { context.getString(R.string.unraid_unavailable) }
            }
            if (action == "restart") {
                send("stop")
                send("start")
            } else {
                send(action)
            }
        }

        suspend fun vmAction(
            instanceId: String,
            id: String,
            action: String,
        ) {
            require(action in setOf("start", "stop", "pause", "resume", "forceStop"))
            val data =
                session(instanceId).mutation(
                    "mutation(\$id: PrefixedID!) { vm { $action(id: \$id) } }",
                    buildJsonObject { put("id", id) },
                )
            check(
                data["vm"]
                    ?.jsonObject
                    ?.get(action)
                    ?.jsonPrimitive
                    ?.booleanOrNull == true,
            ) {
                context.getString(R.string.unraid_failed)
            }
        }

        suspend fun setArrayState(
            instanceId: String,
            start: Boolean,
        ) {
            session(instanceId).mutation(
                "mutation(\$input: ArrayStateInput!) { array { setState(input: \$input) { state } } }",
                buildJsonObject { putJsonObject("input") { put("desiredState", if (start) "START" else "STOP") } },
            )
        }

        suspend fun parityAction(
            instanceId: String,
            action: String,
        ) {
            require(action in setOf("start", "pause", "resume", "cancel"))
            val session = session(instanceId)
            if (action == "start") {
                session.mutation(
                    "mutation(\$correct: Boolean!) { parityCheck { start(correct: \$correct) } }",
                    buildJsonObject { put("correct", false) },
                )
            } else {
                session.mutation("mutation { parityCheck { $action } }")
            }
        }

        private suspend fun load(
            instanceId: String,
            full: Boolean,
        ) = coroutineScope {
            val session = session(instanceId)
            val array = async { session.panel<UnraidArray>(if (full) STORAGE else ARRAY, "array") }
            val docker = async { session.panel<List<UnraidContainer>>(if (full) DOCKER else COUNTS, "docker", "containers") }
            val vms = async { if (full) session.panel<List<UnraidVm>>(VMS, "vms", "domains") else null }
            val info = async { if (full) session.panel<UnraidInfo>(INFO, "info") else null }
            UnraidDashboardSnapshot(array.await(), docker.await(), vms.await(), info.await()).also {
                check(it.array != null || it.containers != null || it.domains != null || it.info != null) {
                    context.getString(R.string.unraid_unavailable)
                }
            }
        }
    }
