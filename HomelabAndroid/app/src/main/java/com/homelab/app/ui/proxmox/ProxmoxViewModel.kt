package com.homelab.app.ui.proxmox

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewModelScope
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.*
import com.homelab.app.data.repository.ProxmoxRepository
import com.homelab.app.data.repository.ServicesRepository
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.UiState
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import javax.inject.Inject

@HiltViewModel
class ProxmoxViewModel
    @Inject
    constructor(
        application: Application,
        private val proxmoxRepository: ProxmoxRepository,
        private val servicesRepository: ServicesRepository,
        private val savedStateHandle: SavedStateHandle,
    ) : AndroidViewModel(application) {
        private fun resolvedMessage(error: Throwable?): String {
            val message = error?.message?.trim().orEmpty()
            return if (message.isNotEmpty()) {
                message
            } else {
                getApplication<Application>().getString(R.string.error_unknown)
            }
        }

        private val prefs: SharedPreferences =
            application.getSharedPreferences(
                "proxmox_favorites",
                Context.MODE_PRIVATE,
            )

        val instanceId: String = checkNotNull(savedStateHandle["instanceId"])

        private val _favoriteIds = MutableStateFlow<Set<String>>(emptySet())
        val favoriteIds: StateFlow<Set<String>> = _favoriteIds.asStateFlow()

        val instances: StateFlow<List<ServiceInstance>> =
            servicesRepository.instancesByType
                .map { it[com.homelab.app.util.ServiceType.PROXMOX].orEmpty() }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

        private val _uiState = MutableStateFlow<UiState<ProxmoxDashboardData>>(UiState.Idle)
        val uiState: StateFlow<UiState<ProxmoxDashboardData>> = _uiState.asStateFlow()

        private val _isRefreshing = MutableStateFlow(false)
        val isRefreshing: StateFlow<Boolean> = _isRefreshing.asStateFlow()

        // Node Detail State
        private val _nodeDetailState = MutableStateFlow<UiState<ProxmoxNodeDetailData>>(UiState.Idle)
        val nodeDetailState: StateFlow<UiState<ProxmoxNodeDetailData>> = _nodeDetailState.asStateFlow()

        // Guest Detail State
        private val _guestDetailState = MutableStateFlow<UiState<ProxmoxGuestDetailData>>(UiState.Idle)
        val guestDetailState: StateFlow<UiState<ProxmoxGuestDetailData>> = _guestDetailState.asStateFlow()

        // Storage Content State
        data class StorageSelection(
            val node: String,
            val storage: String,
            val content: UiState<List<ProxmoxStorageContent>> = UiState.Loading,
        )

        private var storageJob: Job? = null
        private val _storageContentState = MutableStateFlow<StorageSelection?>(null)
        val storageContentState = _storageContentState.asStateFlow()

        // Task Log State
        private val _taskLogState = MutableStateFlow<UiState<List<ProxmoxTaskLogEntry>>>(UiState.Idle)
        val taskLogState: StateFlow<UiState<List<ProxmoxTaskLogEntry>>> = _taskLogState.asStateFlow()
        private val _taskStatusState = MutableStateFlow<UiState<ProxmoxTask>>(UiState.Idle)
        val taskStatusState: StateFlow<UiState<ProxmoxTask>> = _taskStatusState.asStateFlow()

        // Pool Detail State
        private val _poolDetailState = MutableStateFlow<UiState<ProxmoxPoolDetail>>(UiState.Idle)
        val poolDetailState: StateFlow<UiState<ProxmoxPoolDetail>> = _poolDetailState.asStateFlow()

        // Backup Jobs State
        private val _backupJobsState = MutableStateFlow<UiState<List<ProxmoxBackupJob>>>(UiState.Idle)
        val backupJobsState: StateFlow<UiState<List<ProxmoxBackupJob>>> = _backupJobsState.asStateFlow()

        // Firewall Rules State
        private val _firewallRulesState = MutableStateFlow<UiState<List<ProxmoxFirewallRule>>>(UiState.Idle)
        val firewallRulesState: StateFlow<UiState<List<ProxmoxFirewallRule>>> = _firewallRulesState.asStateFlow()

        // Firewall Options State
        private val _firewallOptionsState = MutableStateFlow<UiState<ProxmoxFirewallOptions>>(UiState.Idle)
        val firewallOptionsState: StateFlow<UiState<ProxmoxFirewallOptions>> = _firewallOptionsState.asStateFlow()

        // APT Updates State
        private val _aptUpdatesState = MutableStateFlow<UiState<List<ProxmoxAptPackage>>>(UiState.Idle)
        val aptUpdatesState: StateFlow<UiState<List<ProxmoxAptPackage>>> = _aptUpdatesState.asStateFlow()

        // Node services
        private val _nodeServicesState = MutableStateFlow<UiState<List<ProxmoxNodeService>>>(UiState.Idle)
        val nodeServicesState: StateFlow<UiState<List<ProxmoxNodeService>>> = _nodeServicesState.asStateFlow()
        private val _refreshingServices = MutableStateFlow(false)
        val refreshingServices = _refreshingServices.asStateFlow()

        // HA Resources State
        private val _haResourcesState = MutableStateFlow<UiState<List<ProxmoxHAResource>>>(UiState.Idle)
        val haResourcesState: StateFlow<UiState<List<ProxmoxHAResource>>> = _haResourcesState.asStateFlow()

        // HA Groups State
        private val _haGroupsState = MutableStateFlow<UiState<List<ProxmoxHAGroup>>>(UiState.Idle)
        val haGroupsState: StateFlow<UiState<List<ProxmoxHAGroup>>> = _haGroupsState.asStateFlow()

        // Cluster Resources State
        private val _clusterResourcesState = MutableStateFlow<UiState<List<ProxmoxClusterResource>>>(UiState.Idle)
        val clusterResourcesState: StateFlow<UiState<List<ProxmoxClusterResource>>> = _clusterResourcesState.asStateFlow()

        // Ceph Status State
        private val _cephStatusState = MutableStateFlow<UiState<ProxmoxCephStatus>>(UiState.Idle)
        val cephStatusState: StateFlow<UiState<ProxmoxCephStatus>> = _cephStatusState.asStateFlow()

        // Replication Jobs State
        private val _replicationJobsState = MutableStateFlow<UiState<List<ProxmoxReplicationJob>>>(UiState.Idle)
        val replicationJobsState: StateFlow<UiState<List<ProxmoxReplicationJob>>> = _replicationJobsState.asStateFlow()

        // Clone/Migrate Result State
        private val _actionResultState = MutableStateFlow<UiState<String>>(UiState.Idle)
        val actionResultState: StateFlow<UiState<String>> = _actionResultState.asStateFlow()

        // ISO List State
        private val _isoListState = MutableStateFlow<UiState<List<ProxmoxStorageIso>>>(UiState.Idle)
        val isoListState: StateFlow<UiState<List<ProxmoxStorageIso>>> = _isoListState.asStateFlow()

        // Journal State
        private val _journalState = MutableStateFlow<UiState<List<ProxmoxJournalLine>>>(UiState.Idle)
        val journalState: StateFlow<UiState<List<ProxmoxJournalLine>>> = _journalState.asStateFlow()

        // Next VMID State
        private val _nextVmidState = MutableStateFlow<UiState<String>>(UiState.Idle)
        val nextVmidState: StateFlow<UiState<String>> = _nextVmidState.asStateFlow()

        // Guest Create Result State
        private val _guestCreateResultState = MutableStateFlow<UiState<String>>(UiState.Idle)
        val guestCreateResultState: StateFlow<UiState<String>> = _guestCreateResultState.asStateFlow()

        // Network State
        private val _networkState = MutableStateFlow<UiState<List<ProxmoxNetworkInterface>>>(UiState.Idle)
        val networkState: StateFlow<UiState<List<ProxmoxNetworkInterface>>> = _networkState.asStateFlow()

        // VNC Ticket State
        private val _vncTicketState = MutableStateFlow<UiState<ProxmoxVncTicketData>>(UiState.Idle)
        val vncTicketState: StateFlow<UiState<ProxmoxVncTicketData>> = _vncTicketState.asStateFlow()

        // Global Tasks State
        private val _globalTasksState = MutableStateFlow<UiState<List<ProxmoxTask>>>(UiState.Idle)
        val globalTasksState: StateFlow<UiState<List<ProxmoxTask>>> = _globalTasksState.asStateFlow()

        private val _isGlobalTasksRefreshing = MutableStateFlow(false)
        val isGlobalTasksRefreshing: StateFlow<Boolean> = _isGlobalTasksRefreshing.asStateFlow()

        // Guest Config State
        private val _guestConfigState = MutableStateFlow<UiState<Map<String, String>>>(UiState.Idle)
        val guestConfigState: StateFlow<UiState<Map<String, String>>> = _guestConfigState.asStateFlow()

        // Nodes State (for Guest Create)
        private val _nodesState = MutableStateFlow<UiState<List<String>>>(UiState.Idle)
        val nodesState: StateFlow<UiState<List<String>>> = _nodesState.asStateFlow()

        init {
            loadFavorites()
        }

        private fun loadFavorites() {
            val saved = prefs.getString("proxmox_favorites_$instanceId", "") ?: ""
            _favoriteIds.value = saved.split(",").filter { it.isNotBlank() }.toSet()
        }

        fun toggleFavorite(
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ) {
            val id = "$node-${if (isQemu) "vm" else "lxc"}-$vmid"
            val current = _favoriteIds.value.toMutableSet()
            if (id in current) {
                current.remove(id)
            } else {
                current.add(id)
            }
            _favoriteIds.value = current
            prefs.edit().putString("proxmox_favorites_$instanceId", current.joinToString(",")).apply()
        }

        fun isFavorite(
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ): Boolean {
            val id = "$node-${if (isQemu) "vm" else "lxc"}-$vmid"
            return id in _favoriteIds.value
        }

        private var dashboardJob: Job? = null

        fun fetchAll() = refreshDashboard(false)

        fun pullToRefresh() = refreshDashboard(true)

        private fun refreshDashboard(refreshing: Boolean) {
            dashboardJob?.cancel()
            dashboardJob =
                viewModelScope.launch {
                    _isRefreshing.value = refreshing
                    try {
                        fetchAllInternal()
                    } finally {
                        if (isActive) _isRefreshing.value = false
                    }
                }
        }

        private suspend fun fetchAllInternal() {
            _uiState.value = UiState.Loading
            try {
                val version = proxmoxRepository.getVersion(instanceId)
                val inventory = proxmoxRepository.loadInventory(instanceId)
                val pools =
                    try {
                        proxmoxRepository.getPools(instanceId)
                    } catch (_: Exception) {
                        emptyList()
                    }

                currentCoroutineContext().ensureActive()
                _uiState.value =
                    UiState.Success(
                        ProxmoxDashboardData(
                            version,
                            inventory.nodes,
                            inventory.vms,
                            inventory.lxcs,
                            inventory.storage,
                            pools,
                            inventory.missing,
                        ),
                    )
            } catch (e: Exception) {
                currentCoroutineContext().ensureActive()
                _uiState.value = UiState.Error(resolvedMessage(e)) { fetchAll() }
            }
        }

        fun performAction(
            action: ProxmoxGuestAction,
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ) {
            viewModelScope.launch {
                try {
                    when (action) {
                        ProxmoxGuestAction.START ->
                            if (isQemu) {
                                proxmoxRepository.startVM(
                                    instanceId,
                                    node,
                                    vmid,
                                )
                            } else {
                                proxmoxRepository.startLXC(instanceId, node, vmid)
                            }
                        ProxmoxGuestAction.STOP ->
                            if (isQemu) {
                                proxmoxRepository.stopVM(
                                    instanceId,
                                    node,
                                    vmid,
                                )
                            } else {
                                proxmoxRepository.stopLXC(instanceId, node, vmid)
                            }
                        ProxmoxGuestAction.SHUTDOWN ->
                            if (isQemu) {
                                proxmoxRepository.shutdownVM(
                                    instanceId,
                                    node,
                                    vmid,
                                )
                            } else {
                                proxmoxRepository.shutdownLXC(instanceId, node, vmid)
                            }
                        ProxmoxGuestAction.REBOOT ->
                            if (isQemu) {
                                proxmoxRepository.rebootVM(
                                    instanceId,
                                    node,
                                    vmid,
                                )
                            } else {
                                proxmoxRepository.rebootLXC(instanceId, node, vmid)
                            }
                    }
                    fetchAll()
                } catch (e: Exception) {
                    _actionResultState.value =
                        UiState.Error(
                            getApplication<Application>().getString(R.string.error_action_failed, resolvedMessage(e)),
                        )
                }
            }
        }

        fun fetchNodeDetail(node: String) {
            viewModelScope.launch {
                _nodeDetailState.value = UiState.Loading
                try {
                    val status = proxmoxRepository.getNodeStatus(instanceId, node)
                    val vms =
                        try {
                            proxmoxRepository.getVMs(instanceId, node)
                        } catch (_: Exception) {
                            emptyList()
                        }
                    val lxcs =
                        try {
                            proxmoxRepository.getLXCs(instanceId, node)
                        } catch (_: Exception) {
                            emptyList()
                        }
                    val tasks =
                        try {
                            proxmoxRepository.getNodeTasks(instanceId, node)
                        } catch (_: Exception) {
                            emptyList()
                        }
                    _nodeDetailState.value = UiState.Success(ProxmoxNodeDetailData(status, node, vms, lxcs, tasks))
                } catch (e: Exception) {
                    _nodeDetailState.value = UiState.Error(resolvedMessage(e))
                }
            }
        }

        private var guestJob: Job? = null

        fun fetchGuestDetail(
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ) {
            guestJob?.cancel()
            guestJob =
                viewModelScope.launch {
                    _guestDetailState.value = UiState.Loading
                    try {
                        if (isQemu) {
                            val vm = proxmoxRepository.getVMStatus(instanceId, node, vmid)
                            val snaps =
                                try {
                                    proxmoxRepository.getVMSnapshots(instanceId, node, vmid)
                                } catch (_: Exception) {
                                    emptyList()
                                }
                            ensureActive()
                            _guestDetailState.value = UiState.Success(ProxmoxGuestDetailData(status = vm, snapshots = snaps))
                        } else {
                            val lxc = proxmoxRepository.getLXCStatus(instanceId, node, vmid)
                            val snaps =
                                try {
                                    proxmoxRepository.getLXCSnapshots(instanceId, node, vmid)
                                } catch (_: Exception) {
                                    emptyList()
                                }
                            ensureActive()
                            _guestDetailState.value = UiState.Success(ProxmoxGuestDetailData(lxcStatus = lxc, snapshots = snaps))
                        }
                    } catch (e: Exception) {
                        ensureActive()
                        _guestDetailState.value = UiState.Error(resolvedMessage(e))
                    }
                }
        }

        fun fetchStorageContent(
            node: String,
            storage: String,
        ) {
            storageJob?.cancel()
            val selection = StorageSelection(node, storage)
            _storageContentState.value = selection
            storageJob =
                viewModelScope.launch {
                    val result =
                        try {
                            UiState.Success(proxmoxRepository.getStorageContent(instanceId, node, storage))
                        } catch (e: Exception) {
                            UiState.Error(resolvedMessage(e))
                        }
                    ensureActive()
                    _storageContentState.value = selection.copy(content = result)
                }
        }

        fun fetchTaskLog(
            node: String,
            upid: String,
            showLoading: Boolean = true,
        ) {
            viewModelScope.launch {
                if (showLoading || _taskLogState.value is UiState.Idle) {
                    _taskLogState.value = UiState.Loading
                }
                try {
                    val log = proxmoxRepository.getTaskLog(instanceId, node, upid)
                    _taskLogState.value = UiState.Success(log)
                } catch (e: Exception) {
                    _taskLogState.value = UiState.Error(resolvedMessage(e))
                }
            }
        }

        fun fetchTaskStatus(
            node: String,
            upid: String,
            showLoading: Boolean = true,
        ) {
            viewModelScope.launch {
                if (showLoading || _taskStatusState.value is UiState.Idle) {
                    _taskStatusState.value = UiState.Loading
                }
                try {
                    val status = proxmoxRepository.getTaskStatus(instanceId, node, upid)
                    _taskStatusState.value = UiState.Success(status)
                } catch (e: Exception) {
                    _taskStatusState.value = UiState.Error(resolvedMessage(e))
                }
            }
        }

        suspend fun refreshTaskProgress(
            node: String,
            upid: String,
            showLoading: Boolean = true,
        ) {
            if (showLoading || _taskLogState.value is UiState.Idle) {
                _taskLogState.value = UiState.Loading
            }
            if (showLoading || _taskStatusState.value is UiState.Idle) {
                _taskStatusState.value = UiState.Loading
            }
            try {
                val log = proxmoxRepository.getTaskLog(instanceId, node, upid)
                val status = proxmoxRepository.getTaskStatus(instanceId, node, upid)
                _taskLogState.value = UiState.Success(log)
                _taskStatusState.value = UiState.Success(status)
            } catch (e: Exception) {
                val message = resolvedMessage(e)
                _taskLogState.value = UiState.Error(message)
                _taskStatusState.value = UiState.Error(message)
            }
        }

        fun fetchPoolDetail(poolId: String) {
            viewModelScope.launch {
                _poolDetailState.value = UiState.Loading
                try {
                    val detail = proxmoxRepository.getPoolMembers(instanceId, poolId)
                    _poolDetailState.value = UiState.Success(detail)
                } catch (e: Exception) {
                    _poolDetailState.value = UiState.Error(resolvedMessage(e))
                }
            }
        }

        fun fetchBackupJobs() {
            viewModelScope.launch {
                _backupJobsState.value = UiState.Loading
                try {
                    val jobs = proxmoxRepository.getBackupJobs(instanceId)
                    _backupJobsState.value = UiState.Success(jobs)
                } catch (e: Exception) {
                    _backupJobsState.value = UiState.Error(resolvedMessage(e))
                }
            }
        }

        private val _jobLoadingIds = MutableStateFlow<Set<String>>(emptySet())
        val jobLoadingIds = _jobLoadingIds.asStateFlow()

        // Guest IDs are cluster-wide, and two jobs can target the same guest.
        fun backupKeys(job: ProxmoxBackupJob): Set<String> =
            buildSet {
                add("job:${job.id}")
                job.vmid?.split(",")?.forEach { id ->
                    id.trim().toIntOrNull()?.let { add("guest:$it") }
                }
            }

        fun triggerBackupJob(job: ProxmoxBackupJob) {
            val jobId = job.id ?: return
            val keys = backupKeys(job)
            if (keys.any { it in _jobLoadingIds.value }) return
            _jobLoadingIds.value += keys
            viewModelScope.launch {
                try {
                    proxmoxRepository.triggerBackupJob(instanceId, jobId)
                    fetchBackupJobs()
                } catch (e: Exception) {
                    _backupJobsState.value = UiState.Error(e.message ?: "Backup trigger failed") { fetchBackupJobs() }
                } finally {
                    _jobLoadingIds.value -= keys
                }
            }
        }

        // MARK: - Storage Content Actions

        fun deleteStorageContent(
            node: String,
            storage: String,
            volume: String,
            onSuccess: () -> Unit = {},
        ) {
            val selection = _storageContentState.value ?: return
            if (selection.node != node || selection.storage != storage) return
            val request = storageJob
            viewModelScope.launch {
                try {
                    proxmoxRepository.deleteStorageContent(instanceId, node, storage, volume)
                    if (request !== storageJob) return@launch
                    fetchStorageContent(node, storage)
                    onSuccess()
                } catch (e: Exception) {
                    ensureActive()
                    if (request !== storageJob) return@launch
                    _storageContentState.value =
                        selection.copy(
                            content =
                                UiState.Error(resolvedMessage(e)) {
                                    fetchStorageContent(node, storage)
                                },
                        )
                }
            }
        }

        // MARK: - Firewall Options

        fun fetchFirewallOptions() {
            viewModelScope.launch {
                _firewallOptionsState.value = UiState.Loading
                try {
                    val options = proxmoxRepository.getClusterFirewallOptions(instanceId)
                    _firewallOptionsState.value = UiState.Success(options)
                } catch (e: Exception) {
                    _firewallOptionsState.value = UiState.Error(e.message ?: "Failed to fetch firewall options") { fetchFirewallOptions() }
                }
            }
        }

        fun toggleFirewall(
            enable: Boolean,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.updateClusterFirewallOptions(instanceId, enable)
                    fetchFirewallOptions()
                    onSuccess()
                } catch (e: Exception) {
                    _firewallOptionsState.value = UiState.Error(e.message ?: "Failed to toggle firewall") { fetchFirewallOptions() }
                }
            }
        }

        // MARK: - Replication

        fun triggerReplicationJob(
            id: String,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.triggerReplicationJob(instanceId, id)
                    fetchReplicationJobs()
                    onSuccess()
                } catch (e: Exception) {
                    _replicationJobsState.value = UiState.Error(e.message ?: "Failed to trigger replication") { fetchReplicationJobs() }
                }
            }
        }

        fun fetchFirewallRules() {
            viewModelScope.launch {
                _firewallRulesState.value = UiState.Loading
                try {
                    val rules = proxmoxRepository.getClusterFirewallRules(instanceId)
                    _firewallRulesState.value = UiState.Success(rules)
                } catch (e: Exception) {
                    _firewallRulesState.value = UiState.Error(resolvedMessage(e)) { fetchFirewallRules() }
                }
            }
        }

        fun createSnapshot(
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
            description: String = "",
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.createSnapshot(instanceId, node, vmid, isQemu, snapname, description)
                    fetchGuestDetail(node, vmid, isQemu)
                } catch (e: Exception) {
                    _guestDetailState.value =
                        UiState.Error(e.message ?: "Snapshot creation failed") { fetchGuestDetail(node, vmid, isQemu) }
                }
            }
        }

        fun deleteSnapshot(
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.deleteSnapshot(instanceId, node, vmid, isQemu, snapname)
                    fetchGuestDetail(node, vmid, isQemu)
                } catch (e: Exception) {
                    _guestDetailState.value =
                        UiState.Error(e.message ?: "Snapshot deletion failed") { fetchGuestDetail(node, vmid, isQemu) }
                }
            }
        }

        fun rollbackSnapshot(
            node: String,
            vmid: Int,
            isQemu: Boolean,
            snapname: String,
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.rollbackSnapshot(instanceId, node, vmid, isQemu, snapname)
                    fetchGuestDetail(node, vmid, isQemu)
                } catch (e: Exception) {
                    _guestDetailState.value =
                        UiState.Error(e.message ?: "Snapshot rollback failed") { fetchGuestDetail(node, vmid, isQemu) }
                }
            }
        }

        fun fetchVncTicket(
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ) {
            viewModelScope.launch {
                _vncTicketState.value = UiState.Loading
                try {
                    val instance =
                        servicesRepository.instancesByType
                            .first()
                            .getValue(com.homelab.app.util.ServiceType.PROXMOX)
                            .first { it.id == instanceId }
                    require(instance.apiKey.isNullOrBlank() && instance.token.isNotBlank()) {
                        "Console access requires a Proxmox login ticket"
                    }
                    _vncTicketState.value =
                        UiState.Success(
                            ProxmoxVncTicketData(
                                ticket = instance.token,
                                baseUrl = instance.url.trimEnd('/'),
                                node = node,
                                vmid = vmid,
                                isQemu = isQemu,
                            ),
                        )
                } catch (e: Exception) {
                    _vncTicketState.value =
                        UiState.Error(
                            e.message?.takeIf { it.isNotBlank() }
                                ?: getApplication<Application>().getString(R.string.proxmox_failed_fetch_vnc_ticket),
                        )
                }
            }
        }

        fun fetchGuestConfig(
            node: String,
            vmid: Int,
            isQemu: Boolean,
        ) {
            viewModelScope.launch {
                _guestConfigState.value = UiState.Loading
                try {
                    val config = proxmoxRepository.getGuestConfig(instanceId, node, vmid, isQemu)
                    _guestConfigState.value = UiState.Success(config)
                } catch (e: Exception) {
                    _guestConfigState.value = UiState.Error(e.message ?: "Failed to fetch config")
                }
            }
        }

        fun updateGuestConfig(
            node: String,
            vmid: Int,
            isQemu: Boolean,
            config: Map<String, String>,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.updateGuestConfig(instanceId, node, vmid, isQemu, config)
                    onSuccess()
                } catch (e: Exception) {
                    _guestConfigState.value = UiState.Error(e.message ?: "Failed to update config")
                }
            }
        }

        fun fetchNodeServices(node: String) {
            if (_refreshingServices.value || _nodeServicesState.value is UiState.Loading) return
            if (_nodeServicesState.value is UiState.Success) {
                _refreshingServices.value = true
            } else {
                _nodeServicesState.value = UiState.Loading
            }
            viewModelScope.launch {
                try {
                    val services = proxmoxRepository.getNodeServices(instanceId, node)
                    _nodeServicesState.value = UiState.Success(services.sortedBy { it.service })
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    _nodeServicesState.value = UiState.Error(resolvedMessage(e)) { fetchNodeServices(node) }
                } finally {
                    _refreshingServices.value = false
                }
            }
        }

        fun fetchAptUpdates(node: String) {
            viewModelScope.launch {
                _aptUpdatesState.value = UiState.Loading
                try {
                    val updates = proxmoxRepository.getAptUpdates(instanceId, node)
                    _aptUpdatesState.value = UiState.Success(updates)
                } catch (e: Exception) {
                    _aptUpdatesState.value = UiState.Error(resolvedMessage(e)) { fetchAptUpdates(node) }
                }
            }
        }

        fun fetchHAResources() {
            viewModelScope.launch {
                _haResourcesState.value = UiState.Loading
                try {
                    val resources = proxmoxRepository.getHAResources(instanceId)
                    _haResourcesState.value = UiState.Success(resources)
                } catch (e: Exception) {
                    _haResourcesState.value = UiState.Error(resolvedMessage(e)) { fetchHAResources() }
                }
            }
        }

        fun fetchHAGroups() {
            viewModelScope.launch {
                _haGroupsState.value = UiState.Loading
                try {
                    val groups = proxmoxRepository.getHAGroups(instanceId)
                    _haGroupsState.value = UiState.Success(groups)
                } catch (e: Exception) {
                    _haGroupsState.value = UiState.Error(resolvedMessage(e)) { fetchHAGroups() }
                }
            }
        }

        fun fetchClusterResources() {
            viewModelScope.launch {
                _clusterResourcesState.value = UiState.Loading
                try {
                    val resources = proxmoxRepository.getClusterResources(instanceId)
                    _clusterResourcesState.value = UiState.Success(resources)
                } catch (e: Exception) {
                    _clusterResourcesState.value = UiState.Error(resolvedMessage(e)) { fetchClusterResources() }
                }
            }
        }

        fun fetchCephStatus(node: String) {
            viewModelScope.launch {
                _cephStatusState.value = UiState.Loading
                try {
                    val cephStatus = proxmoxRepository.getCephStatus(instanceId, node)
                    _cephStatusState.value = UiState.Success(cephStatus)
                } catch (e: Exception) {
                    _cephStatusState.value = UiState.Error(e.message ?: "Failed to fetch Ceph status") { fetchCephStatus(node) }
                }
            }
        }

        fun fetchReplicationJobs() {
            viewModelScope.launch {
                _replicationJobsState.value = UiState.Loading
                try {
                    val jobs = proxmoxRepository.getReplicationJobs(instanceId)
                    _replicationJobsState.value = UiState.Success(jobs)
                } catch (e: Exception) {
                    _replicationJobsState.value = UiState.Error(e.message ?: "Failed to fetch replication jobs") { fetchReplicationJobs() }
                }
            }
        }

        fun cloneVM(
            node: String,
            vmid: Int,
            newId: Int,
            name: String,
            fullClone: Boolean = true,
            targetNode: String? = null,
            targetStorage: String? = null,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                _actionResultState.value = UiState.Loading
                try {
                    val body =
                        mutableMapOf(
                            "newid" to newId.toString(),
                            "name" to name,
                            "full" to if (fullClone) "1" else "0",
                        )
                    if (!targetNode.isNullOrBlank()) body["target"] = targetNode
                    if (!targetStorage.isNullOrBlank()) body["storage"] = targetStorage

                    val upid = proxmoxRepository.cloneVM(instanceId, node, vmid, body)
                    _actionResultState.value = UiState.Success(upid)
                    onSuccess()
                } catch (e: Exception) {
                    _actionResultState.value = UiState.Error(e.message ?: "Clone failed")
                }
            }
        }

        fun cloneLXC(
            node: String,
            vmid: Int,
            newId: Int,
            name: String,
            targetNode: String? = null,
            targetStorage: String? = null,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                _actionResultState.value = UiState.Loading
                try {
                    val body =
                        mutableMapOf(
                            "newid" to newId.toString(),
                            "hostname" to name,
                        )
                    if (!targetNode.isNullOrBlank()) body["target"] = targetNode
                    if (!targetStorage.isNullOrBlank()) body["storage"] = targetStorage

                    val upid = proxmoxRepository.cloneLXC(instanceId, node, vmid, body)
                    _actionResultState.value = UiState.Success(upid)
                    onSuccess()
                } catch (e: Exception) {
                    _actionResultState.value = UiState.Error(e.message ?: "Clone failed")
                }
            }
        }

        val resolvedNode = savedStateHandle.getStateFlow<String?>("resolvedNode", null)
        private val _migration = MutableStateFlow<UiState<String>>(UiState.Idle)
        val migration = _migration.asStateFlow()

        fun clearMigration() {
            if (_migration.value !is UiState.Loading) _migration.value = UiState.Idle
        }

        fun migrateGuest(
            node: String,
            vmid: Int,
            target: String,
            isQemu: Boolean,
            online: Boolean,
        ) {
            if (_migration.value is UiState.Loading) return
            _migration.value = UiState.Loading
            viewModelScope.launch {
                val unknown = "Migration completion unknown. Check tasks on $node before trying again."
                try {
                    val body = mutableMapOf("target" to target)
                    val upid =
                        if (isQemu) {
                            body["online"] = if (online) "1" else "0"
                            proxmoxRepository.migrateVM(instanceId, node, vmid, body)
                        } else {
                            proxmoxRepository.migrateLXC(instanceId, node, vmid, body)
                        }
                    check(upid.startsWith("UPID:"))
                    val exit =
                        withTimeoutOrNull(300_000L) {
                            var result: String? = null
                            while (result == null) {
                                val task = proxmoxRepository.getTaskStatus(instanceId, node, upid)
                                if (task.status == "stopped") {
                                    result = task.exitstatus?.takeIf { it.isNotBlank() }
                                }
                                if (result == null) delay(2_000L)
                            }
                            result
                        }
                    ensureActive()
                    _migration.value =
                        when (exit) {
                            null -> UiState.Error(unknown)
                            "OK" -> {
                                savedStateHandle["resolvedNode"] = target
                                UiState.Success(target)
                            }
                            else -> UiState.Error("Migration failed: $exit")
                        }
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    _migration.value = UiState.Error("$unknown ${resolvedMessage(e)}")
                }
            }
        }

        // MARK: - ISO List

        fun fetchIsoList(
            node: String,
            storage: String,
            content: String = "iso",
        ) {
            viewModelScope.launch {
                _isoListState.value = UiState.Loading
                try {
                    val isoList = proxmoxRepository.getIsoList(instanceId, node, storage, content)
                    _isoListState.value = UiState.Success(isoList)
                } catch (e: Exception) {
                    _isoListState.value = UiState.Error(e.message ?: "Failed to fetch ISO list")
                }
            }
        }

        // MARK: - Journal

        fun fetchJournal(
            node: String,
            lastentries: Int = 100,
        ) {
            viewModelScope.launch {
                _journalState.value = UiState.Loading
                try {
                    val journal = proxmoxRepository.getJournal(instanceId, node, lastentries)
                    _journalState.value = UiState.Success(journal)
                } catch (e: Exception) {
                    _journalState.value = UiState.Error(e.message ?: "Failed to fetch journal")
                }
            }
        }

        // MARK: - Next VMID

        fun fetchNextVmid() {
            viewModelScope.launch {
                _nextVmidState.value = UiState.Loading
                try {
                    val nextVmid = proxmoxRepository.getNextVmid(instanceId)
                    _nextVmidState.value = UiState.Success(nextVmid)
                } catch (e: Exception) {
                    _nextVmidState.value = UiState.Error(e.message ?: "Failed to fetch next VMID")
                }
            }
        }

        // MARK: - Guest Create

        fun createGuest(
            node: String,
            isQemu: Boolean,
            body: Map<String, String>,
            templateId: Int? = null,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                _guestCreateResultState.value = UiState.Loading
                try {
                    val upid =
                        if (templateId != null) {
                            if (isQemu) {
                                proxmoxRepository.cloneVM(instanceId, node, templateId, body)
                            } else {
                                proxmoxRepository.cloneLXC(instanceId, node, templateId, body)
                            }
                        } else if (isQemu) {
                            proxmoxRepository.createVM(instanceId, node, body)
                        } else {
                            proxmoxRepository.createLXC(instanceId, node, body)
                        }
                    _guestCreateResultState.value = UiState.Success(upid)
                    onSuccess()
                } catch (e: Exception) {
                    _guestCreateResultState.value = UiState.Error(e.message ?: "Guest creation failed")
                }
            }
        }

        fun clearGuestCreateResult() {
            _guestCreateResultState.value = UiState.Idle
        }

        fun clearActionResult() {
            _actionResultState.value = UiState.Idle
        }

        // MARK: - Global Tasks

        fun fetchGlobalTasks() {
            viewModelScope.launch {
                _globalTasksState.value = UiState.Loading
                try {
                    val nodes = proxmoxRepository.getNodes(instanceId)
                    val allTasks = mutableListOf<ProxmoxTask>()

                    nodes.forEach { node ->
                        try {
                            val tasks = proxmoxRepository.getNodeTasks(instanceId, node.node, limit = 10)
                            allTasks.addAll(tasks)
                        } catch (_: Exception) {
                            // Skip failed nodes, don't fail the whole screen
                        }
                    }

                    val sortedTasks = allTasks.sortedByDescending { it.starttime ?: 0L }
                    _globalTasksState.value = UiState.Success(sortedTasks)
                } catch (e: Exception) {
                    _globalTasksState.value = UiState.Error(e.message ?: "Failed to fetch global tasks") { fetchGlobalTasks() }
                }
            }
        }

        fun refreshGlobalTasks() {
            viewModelScope.launch {
                _isGlobalTasksRefreshing.value = true
                fetchGlobalTasks()
                _isGlobalTasksRefreshing.value = false
            }
        }

        // MARK: - Network

        fun fetchNetwork(node: String) {
            viewModelScope.launch {
                _networkState.value = UiState.Loading
                try {
                    val network = proxmoxRepository.getNodeNetwork(instanceId, node)
                    _networkState.value = UiState.Success(network)
                } catch (e: Exception) {
                    _networkState.value = UiState.Error(e.message ?: "Failed to fetch network interfaces") { fetchNetwork(node) }
                }
            }
        }

        // MARK: - Update Guest Description

        fun updateGuestDescription(
            node: String,
            vmid: Int,
            isQemu: Boolean,
            description: String,
            onSuccess: () -> Unit = {},
        ) {
            viewModelScope.launch {
                try {
                    proxmoxRepository.updateGuestDescription(instanceId, node, vmid, isQemu, description)
                    fetchGuestDetail(node, vmid, isQemu)
                    onSuccess()
                } catch (e: Exception) {
                    _guestDetailState.value = UiState.Error(e.message ?: "Failed to update description")
                }
            }
        }

        fun fetchNodes() {
            viewModelScope.launch {
                _nodesState.value = UiState.Loading
                try {
                    val nodes = proxmoxRepository.getNodes(instanceId).map { it.node }
                    _nodesState.value = UiState.Success(nodes)
                } catch (e: Exception) {
                    _nodesState.value = UiState.Error(e.message ?: "Failed to fetch nodes")
                }
            }
        }
    }

data class ProxmoxDashboardData(
    val version: ProxmoxVersion,
    val nodes: List<ProxmoxNode>,
    val vmsByNode: Map<String, List<ProxmoxVM>>,
    val lxcsByNode: Map<String, List<ProxmoxLXC>>,
    val storageByNode: Map<String, List<ProxmoxStorage>>,
    val pools: List<ProxmoxPool>,
    val missing: List<String>,
) {
    // Collapse capacity only when every presentation explicitly agrees it is shared.
    val capacityRows =
        storageByNode
            .flatMap { (node, disks) -> disks.map { node to it } }
            .groupBy { it.second.storage }
            .values
            .flatMap { rows ->
                if (rows.all { it.second.shared == 1 }) {
                    listOf(rows.firstOrNull { it.second.isActive && it.second.total != null } ?: rows.first())
                } else {
                    rows
                }
            }

    val totalVMs: Int get() = vmsByNode.values.sumOf { it.size }
    val runningVMs: Int get() = vmsByNode.values.sumOf { it.count { vm -> vm.isRunning } }
    val totalLXCs: Int get() = lxcsByNode.values.sumOf { it.size }
    val runningLXCs: Int get() = lxcsByNode.values.sumOf { it.count { lxc -> lxc.isRunning } }
    val onlineNodes: Int get() = nodes.count { it.isOnline }
}

enum class ProxmoxGuestAction {
    START,
    STOP,
    SHUTDOWN,
    REBOOT,
}

data class ProxmoxNodeDetailData(
    val status: ProxmoxNodeStatus,
    val nodeName: String = "",
    val vms: List<ProxmoxVM> = emptyList(),
    val lxcs: List<ProxmoxLXC> = emptyList(),
    val tasks: List<ProxmoxTask> = emptyList(),
)

data class ProxmoxGuestDetailData(
    val status: ProxmoxVM? = null,
    val lxcStatus: ProxmoxLXC? = null,
    val snapshots: List<ProxmoxSnapshot> = emptyList(),
) {
    val vmid: Int get() = status?.vmid ?: (lxcStatus?.vmid ?: 0)
    val name: String get() = status?.displayName ?: (lxcStatus?.displayName ?: "Unknown")
    val isRunning: Boolean get() = status?.isRunning ?: (lxcStatus?.isRunning ?: false)
    val isStopped: Boolean get() = status?.isStopped ?: (lxcStatus?.isStopped ?: false)
    val cpuPercent: Double get() = status?.cpuPercent ?: (lxcStatus?.cpuPercent ?: 0.0)
    val memPercent: Double get() = status?.memPercent ?: (lxcStatus?.memPercent ?: 0.0)
    val disk: Long? get() = status?.disk ?: lxcStatus?.disk
    val maxdisk: Long? get() = status?.maxdisk ?: lxcStatus?.maxdisk
    val diskPercent: Double
        get() {
            val d = disk ?: return 0.0
            val md = maxdisk ?: return 0.0
            return if (md > 0) d.toDouble() / md.toDouble() * 100 else 0.0
        }
    val uptime: String get() = status?.formattedUptime ?: (lxcStatus?.formattedUptime ?: "-")
    val isQemu: Boolean get() = status != null
}

data class ProxmoxVncTicketData(
    val ticket: String,
    val baseUrl: String,
    val node: String,
    val vmid: Int,
    val isQemu: Boolean,
) {
    /**
     * Builds the Proxmox noVNC URL with the ticket set as a cookie.
     * The WebView should set the PVEAuthCookie before loading this URL.
     */
    fun buildConsoleUrl(): String = "$baseUrl/?console=${if (isQemu) "kvm" else "lxc"}&novnc=1&vmid=$vmid&node=$node&resize=off"
}
