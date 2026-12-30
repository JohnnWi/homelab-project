package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.ProxmoxApi
import com.homelab.app.data.remote.dto.proxmox.*
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class ProxmoxRepository
    @Inject
    constructor(
        private val api: ProxmoxApi,
    ) {
        suspend fun refreshTicket(
            url: String,
            username: String,
            currentTicket: String,
            allowSelfSigned: Boolean = false,
        ): ProxmoxAuthTicket {
            val cleanUrl = url.trimEnd('/')
            val body =
                mapOf(
                    "username" to username.trim(),
                    "password" to currentTicket,
                )
            val response =
                api.authenticate(
                    url = "$cleanUrl/api2/json/access/ticket",
                    allowSelfSigned = allowSelfSigned.toString(),
                    credentials = body,
                )
            return response.data
        }

        suspend fun authenticate(
            url: String,
            username: String,
            password: String,
            otp: String? = null,
            realm: String = "pam",
            allowSelfSigned: Boolean = false,
        ): ProxmoxAuthTicket {
            val cleanUrl = url.trimEnd('/')
            val fullUsername = if (username.contains("@")) username else "$username@$realm"
            val body =
                mutableMapOf(
                    "username" to fullUsername,
                    "password" to password,
                    "new-format" to "1",
                )
            if (!otp.isNullOrBlank()) body["otp"] = otp.trim()

            return try {
                val response =
                    api.authenticate(
                        url = "$cleanUrl/api2/json/access/ticket",
                        allowSelfSigned = allowSelfSigned.toString(),
                        credentials = body,
                    )
                val ticket = response.data
                val challenge = decodeTfaChallenge(ticket.ticket)
                if (challenge == null) {
                    ticket
                } else {
                    val secondFactor = otp?.trim().orEmpty()
                    if (secondFactor.isBlank()) {
                        if (challenge.requiresWebAuthnOnly) {
                            throw Exception(
                                "This Proxmox account requires a WebAuthn or U2F challenge. Use an API token, a recovery key, or a TOTP-enabled account for app access.",
                            )
                        }
                        throw Exception("2FA code required. Please enter your TOTP or recovery key.")
                    }

                    api
                        .authenticate(
                            url = "$cleanUrl/api2/json/access/ticket",
                            allowSelfSigned = allowSelfSigned.toString(),
                            credentials =
                                mapOf(
                                    "username" to fullUsername,
                                    "password" to "${tfaResponsePrefix(secondFactor, challenge)}:$secondFactor",
                                    "tfa-challenge" to ticket.ticket,
                                    "new-format" to "1",
                                ),
                        ).data
                }
            } catch (e: Exception) {
                if (e is retrofit2.HttpException && e.code() == 401) {
                    if (!otp.isNullOrBlank()) {
                        throw Exception("The second-factor code was rejected. Verify your TOTP or recovery key and try again.")
                    }
                    throw Exception("Authentication failed. Check your credentials and realm.")
                }
                throw e
            }
        }

        private data class ParsedTfaChallenge(
            val supportsTotp: Boolean,
            val supportsRecovery: Boolean,
            val requiresWebAuthnOnly: Boolean,
        )

        private fun decodeTfaChallenge(ticket: String): ParsedTfaChallenge? {
            val parts = ticket.split(':')
            if (parts.size < 2) return null
            val rawChallenge = parts[1]
            if (!rawChallenge.startsWith("!tfa!")) return null
            val decoded = java.net.URLDecoder.decode(rawChallenge.removePrefix("!tfa!"), Charsets.UTF_8.name())
            val challenge = Json.parseToJsonElement(decoded).jsonObject
            val supportsTotp = challenge["totp"]?.jsonPrimitive?.contentOrNull == "true"
            val recovery = challenge["recovery"]?.jsonPrimitive?.contentOrNull
            val supportsRecovery = !recovery.isNullOrBlank() && recovery.lowercase() != "unavailable"
            val hasWebauthn = challenge["webauthn"] != null
            val hasU2f = challenge["u2f"] != null
            return ParsedTfaChallenge(
                supportsTotp = supportsTotp,
                supportsRecovery = supportsRecovery,
                requiresWebAuthnOnly = !supportsTotp && !supportsRecovery && (hasWebauthn || hasU2f),
            )
        }

        private fun tfaResponsePrefix(
            secondFactor: String,
            challenge: ParsedTfaChallenge,
        ): String {
            if (challenge.supportsTotp && !challenge.supportsRecovery) {
                return "totp"
            }
            if (challenge.supportsRecovery && !challenge.supportsTotp) {
                return "recovery"
            }
            val trimmed = secondFactor.trim()
            return if (trimmed.all(Char::isDigit) && trimmed.length in 6..8) "totp" else "recovery"
        }

        suspend fun authenticateWithApiToken(
            url: String,
            apiToken: String,
            allowSelfSigned: Boolean = false,
        ) {
            val cleanUrl = url.trimEnd('/')
            val normalizedToken = apiToken.trim()
            require(normalizedToken.isNotBlank()) { "Proxmox API token is required" }
            api.validateApiToken(
                url = "$cleanUrl/api2/json/version",
                allowSelfSigned = allowSelfSigned.toString(),
                authorization = "PVEAPIToken=$normalizedToken",
            )
        }

        suspend fun getVersion(instanceId: String): ProxmoxVersion = api.getVersion(instanceId = instanceId).data

        data class Inventory(
            val nodes: List<ProxmoxNode>,
            val vms: Map<String, List<ProxmoxVM>>,
            val lxcs: Map<String, List<ProxmoxLXC>>,
            val storage: Map<String, List<ProxmoxStorage>>,
            val missing: List<String>,
        ) {
            enum class Coverage { COMPLETE, PARTIAL, EMPTY }

            val coverage =
                when {
                    missing.isNotEmpty() -> Coverage.PARTIAL
                    vms.isEmpty() && lxcs.isEmpty() -> Coverage.EMPTY
                    else -> Coverage.COMPLETE
                }
        }

        suspend fun loadInventory(instanceId: String): Inventory =
            coroutineScope {
                val nodes = getNodes(instanceId)
                val missing = java.util.Collections.synchronizedList(mutableListOf<String>())
                val vms = mutableMapOf<Int, Pair<String, ProxmoxVM>>()
                val lxcs = mutableMapOf<Int, Pair<String, ProxmoxLXC>>()
                val storage = mutableMapOf<Pair<String, String>, ProxmoxStorage>()
                val rows =
                    try {
                        getClusterResources(instanceId)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (_: Exception) {
                        null
                    }

                if (rows != null) {
                    for (row in rows) {
                        if (row.isTemplate || !(row.isQemu || row.isLXC || row.isStorage)) continue
                        val node = row.node
                        val id = row.vmid ?: row.id?.substringAfterLast('/')?.toIntOrNull()
                        if (node.isNullOrBlank() || (!row.isStorage && id == null)) {
                            missing += row.id ?: "${row.node}/${row.type}"
                            continue
                        }
                        with(row) {
                            when {
                                isQemu ->
                                    vms[requireNotNull(id)] = node to
                                        ProxmoxVM(
                                            requireNotNull(id),
                                            name,
                                            status,
                                            cpu,
                                            maxcpu,
                                            mem,
                                            maxmem,
                                            disk,
                                            maxdisk,
                                            uptime = uptime,
                                            tags = tags,
                                        )
                                isLXC ->
                                    lxcs[requireNotNull(id)] = node to
                                        ProxmoxLXC(
                                            requireNotNull(id),
                                            name,
                                            status,
                                            cpu,
                                            maxcpu,
                                            mem,
                                            maxmem,
                                            disk,
                                            maxdisk,
                                            uptime = uptime,
                                            tags = tags,
                                        )
                                else -> {
                                    val key = row.storage ?: row.id?.substringAfterLast('/')
                                    if (key.isNullOrBlank()) {
                                        missing += "$node/storage"
                                    } else {
                                        storage[node to key] =
                                            ProxmoxStorage(
                                                key,
                                                plugintype,
                                                disk,
                                                maxdisk,
                                                active = status?.let { if (it == "available") 1 else 0 },
                                                content = content,
                                                shared = shared,
                                            )
                                    }
                                }
                            }
                        }
                    }
                } else {
                    missing += "cluster/resources"
                    val limit = Semaphore(4)

                    suspend fun <T> read(
                        path: String,
                        request: suspend () -> List<T>,
                    ): List<T> {
                        val result =
                            try {
                                limit.withPermit { request() }
                            } catch (e: CancellationException) {
                                throw e
                            } catch (_: Exception) {
                                null
                            }
                        if (result == null) missing += path
                        return result.orEmpty()
                    }
                    // Collect in node order so duplicate placements resolve deterministically.
                    nodes.filterNot { it.isOnline }.forEach { missing += "${it.node}/offline" }
                    nodes
                        .filter { it.isOnline }
                        .map { host ->
                            async {
                                val node = host.node
                                val vm = async { read("$node/qemu") { getVMs(instanceId, node) } }
                                val ct = async { read("$node/lxc") { getLXCs(instanceId, node) } }
                                val disks = read("$node/storage") { getStorage(instanceId, node) }
                                Triple(vm.await(), ct.await(), disks) to node
                            }
                        }.awaitAll()
                        .forEach { (items, node) ->
                            items.first.forEach { vms[it.vmid] = node to it }
                            items.second.forEach { lxcs[it.vmid] = node to it }
                            items.third.forEach { storage[node to it.storage] = it }
                        }
                }
                Inventory(
                    nodes,
                    vms.values.groupBy({ it.first }, { it.second }),
                    lxcs.values.groupBy({ it.first }, { it.second }),
                    storage.entries.groupBy({ it.key.first }, { it.value }),
                    missing,
                )
            }

        suspend fun getNodes(instanceId: String): List<ProxmoxNode> = api.getNodes(instanceId = instanceId).data

        suspend fun getVMs(
            instanceId: String,
            node: String,
        ): List<ProxmoxVM> =
            api.getVMs(instanceId = instanceId, node = node).data.filter {
                it.template != 1
            }

        suspend fun getLXCs(
            instanceId: String,
            node: String,
        ): List<ProxmoxLXC> =
            api.getLXCs(instanceId = instanceId, node = node).data.filter {
                it.template != 1
            }

        suspend fun getStorage(
            instanceId: String,
            node: String,
        ): List<ProxmoxStorage> = api.getStorage(instanceId = instanceId, node = node).data

        suspend fun getTasks(
            instanceId: String,
            node: String,
            limit: Int = 20,
        ): List<ProxmoxTask> = api.getTasks(instanceId = instanceId, node = node, limit = limit).data

        suspend fun getTaskLog(
            instanceId: String,
            node: String,
            upid: String,
            limit: Int = 100,
        ): List<ProxmoxTaskLogEntry> = api.getTaskLog(instanceId = instanceId, node = node, upid = upid, limit = limit).data

        suspend fun getTaskStatus(
            instanceId: String,
            node: String,
            upid: String,
        ): ProxmoxTask = api.getTaskStatus(instanceId = instanceId, node = node, upid = upid).data

        suspend fun getPools(instanceId: String): List<ProxmoxPool> = api.getPools(instanceId = instanceId).data

        suspend fun getPoolMembers(
            instanceId: String,
            poolId: String,
        ): ProxmoxPoolDetail = api.getPoolMembers(instanceId = instanceId, poolid = poolId).data

        // MARK: - Snapshots

        suspend fun createSnapshot(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
            description: String = "",
        ): String {
            val body = mutableMapOf("snapname" to snapname)
            if (description.isNotBlank()) body["description"] = description
            return if (isQemu) {
                api.createVMSnapshot(instanceId = instanceId, node = node, vmid = vmid, body = body).data
            } else {
                api.createLXCSnapshot(instanceId = instanceId, node = node, vmid = vmid, body = body).data
            }
        }

        suspend fun deleteSnapshot(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
        ) {
            if (isQemu) {
                api.deleteVMSnapshot(instanceId = instanceId, node = node, vmid = vmid, snapname = snapname)
            } else {
                api.deleteLXCSnapshot(instanceId = instanceId, node = node, vmid = vmid, snapname = snapname)
            }
        }

        suspend fun rollbackSnapshot(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
        ) {
            if (isQemu) {
                api.rollbackVMSnapshot(instanceId = instanceId, node = node, vmid = vmid, snapname = snapname)
            } else {
                api.rollbackLXCSnapshot(instanceId = instanceId, node = node, vmid = vmid, snapname = snapname)
            }
        }

        suspend fun getClusterResources(instanceId: String): List<ProxmoxClusterResource> =
            api.getClusterResources(instanceId = instanceId).data

        suspend fun getBackupJobs(instanceId: String): List<ProxmoxBackupJob> = api.getBackupJobs(instanceId = instanceId).data

        suspend fun triggerBackupJob(
            instanceId: String,
            jobId: String,
        ) {
            val job =
                getBackupJobs(instanceId).firstOrNull { it.id == jobId }
                    ?: error("Backup job not found")
            require(!job.vmid.isNullOrBlank()) { "Run now requires explicit guest IDs" }
            val ids = job.vmid.split(",").map { it.trim().toIntOrNull() ?: error("Invalid guest ID: $it") }
            val params =
                buildMap {
                    job.storage?.let { put("storage", it) }
                    job.mode?.let { put("mode", it) }
                    job.compress?.let { put("compress", it) }
                }
            val node = job.node?.takeIf { it.isNotBlank() }
            val nodes = mutableMapOf<Int, String>()
            if (node == null) {
                val inventory = loadInventory(instanceId)
                inventory.vms.forEach { (host, guests) -> guests.forEach { nodes[it.vmid] = host } }
                inventory.lxcs.forEach { (host, guests) -> guests.forEach { nodes[it.vmid] = host } }
            }
            val failures = mutableListOf<String>()
            for (id in ids.distinct()) {
                try {
                    val host = node ?: nodes[id] ?: error("Node not found")
                    api.createBackup(instanceId = instanceId, node = host, body = params + ("vmid" to id.toString()))
                } catch (e: kotlinx.coroutines.CancellationException) {
                    throw e
                } catch (e: Exception) {
                    failures.add("Guest $id: ${e.message}")
                }
            }
            check(failures.isEmpty()) { failures.joinToString("\n") }
        }

        suspend fun getClusterFirewallRules(instanceId: String): List<ProxmoxFirewallRule> =
            api.getClusterFirewallRules(instanceId = instanceId).data

        suspend fun getClusterFirewallOptions(instanceId: String): ProxmoxFirewallOptions =
            api.getClusterFirewallOptions(instanceId = instanceId).data

        suspend fun updateClusterFirewallOptions(
            instanceId: String,
            enable: Boolean,
        ) {
            api.updateClusterFirewallOptions(instanceId = instanceId, body = mapOf("enable" to if (enable) "1" else "0"))
        }

        // MARK: - Storage Content Actions

        suspend fun deleteStorageContent(
            instanceId: String,
            node: String,
            storage: String,
            volume: String,
        ) {
            api.deleteStorageContent(instanceId = instanceId, node = node, storage = storage, volume = volume)
        }

        // MARK: - APT Updates

        suspend fun getNodeServices(
            instanceId: String,
            node: String,
        ): List<ProxmoxNodeService> = api.getNodeServices(instanceId = instanceId, node = node).data

        suspend fun getAptUpdates(
            instanceId: String,
            node: String,
        ): List<ProxmoxAptPackage> = api.getAptUpdates(instanceId = instanceId, node = node).data

        // MARK: - HA Resources

        suspend fun getHAResources(instanceId: String): List<ProxmoxHAResource> = api.getHAResources(instanceId = instanceId).data

        suspend fun getHAGroups(instanceId: String): List<ProxmoxHAGroup> = api.getHAGroups(instanceId = instanceId).data

        // MARK: - Ceph

        suspend fun getCephStatus(
            instanceId: String,
            node: String,
        ): ProxmoxCephStatus = api.getCephStatus(instanceId = instanceId, node = node).data

        // MARK: - Replication

        suspend fun getReplicationJobs(instanceId: String): List<ProxmoxReplicationJob> =
            api.getReplicationJobs(instanceId = instanceId).data

        suspend fun triggerReplicationJob(
            instanceId: String,
            id: String,
        ) {
            val source = getReplicationJobs(instanceId).firstOrNull { it.id == id }?.source
            require(!source.isNullOrBlank()) { "Missing source node for replication job $id" }
            api.triggerReplicationJob(instanceId = instanceId, node = source, id = id)
        }

        // MARK: - Clone & Migrate

        suspend fun cloneVM(
            instanceId: String,
            node: String,
            vmid: Int,
            body: Map<String, String>,
        ): String = api.cloneVM(instanceId = instanceId, node = node, vmid = vmid, body = body).data

        suspend fun migrateVM(
            instanceId: String,
            node: String,
            vmid: Int,
            body: Map<String, String>,
        ): String = api.migrateVM(instanceId = instanceId, node = node, vmid = vmid, body = body).data

        suspend fun cloneLXC(
            instanceId: String,
            node: String,
            vmid: Int,
            body: Map<String, String>,
        ): String = api.cloneLXC(instanceId = instanceId, node = node, vmid = vmid, body = body).data

        suspend fun migrateLXC(
            instanceId: String,
            node: String,
            vmid: Int,
            body: Map<String, String>,
        ): String = api.migrateLXC(instanceId = instanceId, node = node, vmid = vmid, body = body).data

        // MARK: - Details

        suspend fun getNodeStatus(
            instanceId: String,
            node: String,
        ): ProxmoxNodeStatus = api.getNodeStatus(instanceId = instanceId, node = node).data

        suspend fun getVMStatus(
            instanceId: String,
            node: String,
            vmid: Int,
        ): ProxmoxVM = api.getVMStatus(instanceId = instanceId, node = node, vmid = vmid).data

        suspend fun getLXCStatus(
            instanceId: String,
            node: String,
            vmid: Int,
        ): ProxmoxLXC = api.getLXCStatus(instanceId = instanceId, node = node, vmid = vmid).data

        suspend fun getVMSnapshots(
            instanceId: String,
            node: String,
            vmid: Int,
        ): List<ProxmoxSnapshot> = api.getVMSnapshots(instanceId = instanceId, node = node, vmid = vmid).data

        suspend fun getLXCSnapshots(
            instanceId: String,
            node: String,
            vmid: Int,
        ): List<ProxmoxSnapshot> = api.getLXCSnapshots(instanceId = instanceId, node = node, vmid = vmid).data

        suspend fun getStorageContent(
            instanceId: String,
            node: String,
            storage: String,
        ): List<ProxmoxStorageContent> = api.getStorageContent(instanceId = instanceId, node = node, storage = storage).data

        suspend fun getNodeTasks(
            instanceId: String,
            node: String,
            limit: Int = 20,
        ): List<ProxmoxTask> = api.getNodeTasks(instanceId = instanceId, node = node, limit = limit).data

        // MARK: - Guest Config

        suspend fun getGuestConfig(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ): Map<String, String> =
            if (isQemu) {
                api.getVMConfig(instanceId = instanceId, node = node, vmid = vmid).data
            } else {
                api.getLXCConfig(instanceId = instanceId, node = node, vmid = vmid).data
            }

        suspend fun updateGuestConfig(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
            config: Map<String, String>,
        ) {
            if (isQemu) {
                api.updateVMConfig(instanceId = instanceId, node = node, vmid = vmid, config = config)
            } else {
                api.updateLXCConfig(instanceId = instanceId, node = node, vmid = vmid, config = config)
            }
        }

        // MARK: - Actions

        suspend fun startVM(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.startVM(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun stopVM(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.stopVM(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun shutdownVM(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.shutdownVM(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun rebootVM(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.rebootVM(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun startLXC(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.startLXC(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun stopLXC(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.stopLXC(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun shutdownLXC(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.shutdownLXC(instanceId = instanceId, node = node, vmid = vmid)
        }

        suspend fun rebootLXC(
            instanceId: String,
            node: String,
            vmid: Int,
        ) {
            api.rebootLXC(instanceId = instanceId, node = node, vmid = vmid)
        }

        // MARK: - ISO & Journal & Create Guest

        suspend fun getIsoList(
            instanceId: String,
            node: String,
            storage: String,
            content: String = "iso",
        ): List<ProxmoxStorageIso> =
            api
                .getStorageIsoList(
                    instanceId = instanceId,
                    node = node,
                    storage = storage,
                    content = content,
                ).data

        suspend fun getJournal(
            instanceId: String,
            node: String,
            lastentries: Int = 100,
        ): List<ProxmoxJournalLine> = api.getNodeJournal(instanceId = instanceId, node = node, lastentries = lastentries).data

        suspend fun getNextVmid(instanceId: String): String = api.getNextVmid(instanceId = instanceId).data

        suspend fun createVM(
            instanceId: String,
            node: String,
            body: Map<String, String>,
        ): String = api.createVM(instanceId = instanceId, node = node, body = body).data

        suspend fun createLXC(
            instanceId: String,
            node: String,
            body: Map<String, String>,
        ): String = api.createLXC(instanceId = instanceId, node = node, body = body).data

        // MARK: - Network Interfaces

        suspend fun getNodeNetwork(
            instanceId: String,
            node: String,
        ): List<ProxmoxNetworkInterface> = api.getNodeNetwork(instanceId = instanceId, node = node).data

        // MARK: - Update Guest Description/Notes

        suspend fun updateGuestDescription(
            instanceId: String,
            node: String,
            vmid: Int,
            isQemu: Boolean,
            description: String,
        ) {
            val body = mapOf("description" to description)
            if (isQemu) {
                api.updateVMDescription(instanceId = instanceId, node = node, vmid = vmid, body = body)
            } else {
                api.updateLXCDescription(instanceId = instanceId, node = node, vmid = vmid, body = body)
            }
        }

        // MARK: - Helpers

        companion object {
            private fun formatBytes(bytes: Double): String =
                when {
                    bytes >= 1_099_511_627_776 -> String.format("%.1f TB", bytes / 1_099_511_627_776)
                    bytes >= 1_073_741_824 -> String.format("%.1f GB", bytes / 1_073_741_824)
                    bytes >= 1_048_576 -> String.format("%.1f MB", bytes / 1_048_576)
                    bytes >= 1024 -> String.format("%.1f KB", bytes / 1024)
                    else -> "${bytes.toLong()} B"
                }
        }
    }
