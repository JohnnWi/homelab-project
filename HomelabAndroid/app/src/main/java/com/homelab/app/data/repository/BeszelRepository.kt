package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.BeszelApi
import com.homelab.app.data.remote.dto.beszel.BeszelContainerRecord
import com.homelab.app.data.remote.dto.beszel.BeszelContainerStatsRecord
import com.homelab.app.data.remote.dto.beszel.BeszelSmartDevice
import com.homelab.app.data.remote.dto.beszel.BeszelSystem
import com.homelab.app.data.remote.dto.beszel.BeszelSystemDetails
import com.homelab.app.data.remote.dto.beszel.BeszelSystemRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class BeszelRepository
    @Inject
    constructor(
        private val api: BeszelApi,
        private val serviceInstancesRepository: ServiceInstancesRepository,
    ) {
        suspend fun authenticate(
            url: String,
            email: String,
            password: String,
            fallbackUrl: String? = null,
            allowSelfSigned: Boolean = false,
        ): String {
            val candidates =
                listOf(url, fallbackUrl.orEmpty())
                    .mapNotNull { raw -> raw.trim().trimEnd('/').takeIf { it.isNotBlank() } }
                    .distinct()
            var lastError: Exception? = null
            for (candidate in candidates) {
                val cleanUrl = "$candidate/api/collections/users/auth-with-password"
                try {
                    // Interceptor refresh must not queue behind requests occupying OkHttp's async slots.
                    val call =
                        api.authenticate(
                            url = cleanUrl,
                            allowSelfSigned = allowSelfSigned.toString(),
                            credentials = mapOf("identity" to email, "password" to password),
                        )
                    val response = withContext(Dispatchers.IO) { call.execute() }
                    if (!response.isSuccessful) throw retrofit2.HttpException(response)
                    return response.body()?.token?.takeIf { it.isNotBlank() }
                        ?: throw IllegalStateException("Missing Beszel token")
                } catch (e: kotlinx.coroutines.CancellationException) {
                    throw e
                } catch (e: Exception) {
                    if (e is retrofit2.HttpException && e.code() == 400) {
                        // Pocketbase often throws 400 for bad auth
                        throw Exception("Authentication failed. Check your credentials and URL.")
                    } else if (e is retrofit2.HttpException && e.code() in listOf(401, 403, 429)) {
                        throw e
                    } else {
                        lastError = e
                    }
                }
            }
            throw lastError ?: Exception("Authentication failed. Check your credentials and URL.")
        }

        suspend fun getSystems(instanceId: String): List<BeszelSystem> {
            val perPage = 50
            val systems = mutableListOf<BeszelSystem>()
            for (page in 1..20) {
                val response = api.getSystems(page = page, perPage = perPage, instanceId = instanceId)
                systems.addAll(response.items)
                val total = response.totalItems
                if (response.items.size < perPage || (total != null && systems.size >= total)) break
            }
            return systems.sortedBy { it.name.lowercase() }
        }

        suspend fun getSystem(
            instanceId: String,
            id: String,
        ): BeszelSystem = api.getSystem(instanceId = instanceId, id = id)

        suspend fun getSystemDetails(
            instanceId: String,
            systemId: String,
        ): BeszelSystemDetails? {
            val filter = "system='$systemId'"
            val response = api.getSystemDetails(instanceId = instanceId, filter = filter, limit = 1)
            return response.items.firstOrNull()
        }

        suspend fun getSystemRecords(
            instanceId: String,
            systemId: String,
            limit: Int = 60,
        ): List<BeszelSystemRecord> {
            val filter = "system='$systemId'"
            val response = api.getSystemRecords(instanceId = instanceId, filter = filter, limit = limit)
            return response.items
        }

        suspend fun getSmartDevices(
            instanceId: String,
            systemId: String,
        ): List<BeszelSmartDevice> {
            val filter = "system='$systemId'"
            val perPage = 50
            val devices = mutableListOf<BeszelSmartDevice>()
            for (page in 1..20) {
                val response = api.getSmartDevices(instanceId = instanceId, filter = filter, page = page, perPage = perPage)
                devices.addAll(response.items)
                val total = response.totalItems
                if (response.items.isEmpty() || (if (total != null) devices.size >= total else response.items.size < perPage)) break
            }
            return devices
        }

        suspend fun getContainers(
            instanceId: String,
            systemId: String,
        ): List<BeszelContainerRecord> {
            val filter = "system='$systemId'"
            val response = api.getContainers(instanceId = instanceId, filter = filter)
            return response.items
        }

        suspend fun getContainerStats(
            instanceId: String,
            systemId: String,
            limit: Int = 240,
        ): List<BeszelContainerStatsRecord> {
            val filter = "system='$systemId'"
            val response = api.getContainerStats(instanceId = instanceId, filter = filter, limit = limit)
            return response.items
        }

        suspend fun getContainerLogs(
            instanceId: String,
            token: String,
            systemId: String,
            containerId: String,
        ): String {
            val response =
                api.getContainerLogs(
                    instanceId = instanceId,
                    authorization = "Bearer $token",
                    systemId = systemId,
                    containerId = containerId,
                )
            val raw = response.string()
            return formatLogs(raw)
        }

        suspend fun getContainerInfo(
            instanceId: String,
            token: String,
            systemId: String,
            containerId: String,
        ): String {
            val response =
                api.getContainerInfo(
                    instanceId = instanceId,
                    authorization = "Bearer $token",
                    systemId = systemId,
                    containerId = containerId,
                )
            val raw = response.string()
            return try {
                val json = org.json.JSONObject(raw)
                json.toString(2)
            } catch (_: Exception) {
                raw
            }
        }

        private fun formatLogs(raw: String): String =
            try {
                val json = org.json.JSONObject(raw)
                val logs = json.optString("logs", "")
                if (logs.isNotEmpty()) {
                    logs
                        .replace("\\n", "\n")
                        .replace("\\t", "\t")
                        .replace("\\\"", "\"")
                        .replace("\\/", "/")
                } else {
                    json.toString(2)
                }
            } catch (_: Exception) {
                raw
            }

        suspend fun refreshStoredToken(instanceId: String): String? {
            val instance = serviceInstancesRepository.getInstance(instanceId) ?: return null
            val email = instance.username?.takeIf { it.isNotBlank() } ?: return null
            val password = instance.password?.takeIf { it.isNotBlank() } ?: return null
            val newToken =
                authenticate(
                    url = instance.url,
                    email = email,
                    password = password,
                    fallbackUrl = instance.fallbackUrl,
                    allowSelfSigned = instance.allowSelfSigned,
                )
            val current = serviceInstancesRepository.getInstance(instanceId) ?: return null
            if (current != instance) return null
            serviceInstancesRepository.saveInstance(current.copy(token = newToken))
            return newToken
        }
    }
