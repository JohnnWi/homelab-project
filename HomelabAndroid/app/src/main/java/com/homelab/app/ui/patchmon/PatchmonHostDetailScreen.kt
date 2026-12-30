package com.homelab.app.ui.patchmon

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Notes
import androidx.compose.material.icons.automirrored.filled.ViewList
import androidx.compose.material.icons.filled.DeleteForever
import androidx.compose.material.icons.filled.Hub
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.NetworkCheck
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.SyncAlt
import androidx.compose.material.icons.filled.TaskAlt
import androidx.compose.material.icons.filled.Update
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.patchmon.PatchmonAgentQueueResponse
import com.homelab.app.data.remote.dto.patchmon.PatchmonHostInfo
import com.homelab.app.data.remote.dto.patchmon.PatchmonHostNetwork
import com.homelab.app.data.remote.dto.patchmon.PatchmonHostStats
import com.homelab.app.data.remote.dto.patchmon.PatchmonHostSystem
import com.homelab.app.data.remote.dto.patchmon.PatchmonIntegrationsResponse
import com.homelab.app.data.remote.dto.patchmon.PatchmonNotesResponse
import com.homelab.app.data.remote.dto.patchmon.PatchmonPackagesResponse
import com.homelab.app.data.remote.dto.patchmon.PatchmonReportsResponse
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class, ExperimentalAnimationApi::class)
@Composable
fun PatchmonHostDetailScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: PatchmonHostDetailViewModel = hiltViewModel(),
) {
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val selectedTab by viewModel.selectedTab.collectAsStateWithLifecycle()
    val infoState by viewModel.infoState.collectAsStateWithLifecycle()
    val statsState by viewModel.statsState.collectAsStateWithLifecycle()
    val systemState by viewModel.systemState.collectAsStateWithLifecycle()
    val networkState by viewModel.networkState.collectAsStateWithLifecycle()
    val packagesState by viewModel.packagesState.collectAsStateWithLifecycle()
    val reportsState by viewModel.reportsState.collectAsStateWithLifecycle()
    val agentQueueState by viewModel.agentQueueState.collectAsStateWithLifecycle()
    val notesState by viewModel.notesState.collectAsStateWithLifecycle()
    val integrationsState by viewModel.integrationsState.collectAsStateWithLifecycle()
    val dockerEnabled by viewModel.dockerEnabled.collectAsStateWithLifecycle()
    val updatesOnly by viewModel.updatesOnly.collectAsStateWithLifecycle()
    val isDeleting by viewModel.isDeleting.collectAsStateWithLifecycle()
    val isDeleted by viewModel.isDeleted.collectAsStateWithLifecycle()
    val deleteError by viewModel.deleteError.collectAsStateWithLifecycle()

    val accent = ServiceType.PATCHMON.primaryColor
    var showDeleteDialog by remember { mutableStateOf(false) }

    val hostName =
        (infoState as? UiState.Success)
            ?.data
            ?.friendlyName
            ?.ifBlank {
                (infoState as? UiState.Success)?.data?.hostname.orEmpty()
            }.orEmpty()
            .ifBlank { stringResource(R.string.patchmon_host_detail_title) }

    val tabs =
        remember(selectedTab, dockerEnabled) {
            buildList {
                add(PatchmonHostDetailViewModel.DetailTab.OVERVIEW)
                add(PatchmonHostDetailViewModel.DetailTab.SYSTEM)
                add(PatchmonHostDetailViewModel.DetailTab.NETWORK)
                add(PatchmonHostDetailViewModel.DetailTab.PACKAGES)
                add(PatchmonHostDetailViewModel.DetailTab.REPORTS)
                add(PatchmonHostDetailViewModel.DetailTab.AGENT)
                if (dockerEnabled) add(PatchmonHostDetailViewModel.DetailTab.DOCKER)
                add(PatchmonHostDetailViewModel.DetailTab.NOTES)
            }
        }
    val tabListState = rememberLazyListState()

    LaunchedEffect(dockerEnabled, selectedTab) {
        if (!dockerEnabled && selectedTab == PatchmonHostDetailViewModel.DetailTab.DOCKER) {
            viewModel.selectTab(PatchmonHostDetailViewModel.DetailTab.OVERVIEW)
        }
    }

    LaunchedEffect(selectedTab, tabs) {
        val selectedIndex = tabs.indexOf(selectedTab).coerceAtLeast(0)
        tabListState.animateScrollToItem((selectedIndex - 1).coerceAtLeast(0))
    }

    LaunchedEffect(isDeleted) {
        if (isDeleted) onNavigateBack()
    }

    ServicePage(
        ServiceType.PATCHMON,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = hostName,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.titleLarge,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = viewModel::refreshCurrentTab) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                    IconButton(onClick = { showDeleteDialog = true }) {
                        Icon(
                            imageVector = Icons.Default.DeleteForever,
                            contentDescription = stringResource(R.string.patchmon_delete_host),
                            tint = MaterialTheme.colorScheme.error,
                        )
                    }
                },
                colors =
                    androidx.compose.material3.TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = MaterialTheme.colorScheme.onSurface,
                        navigationIconContentColor = MaterialTheme.colorScheme.onSurface,
                        actionIconContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    ),
            )
        },
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize(),
        ) {
            Column(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .padding(paddingValues),
            ) {
                ServiceInstancePicker(
                    instances = instances,
                    selectedInstanceId = viewModel.instanceId,
                    onInstanceSelected = { instance -> onNavigateToInstance(instance.id) },
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    label = stringResource(R.string.patchmon_instance_label),
                )

                if (!deleteError.isNullOrBlank()) {
                    InlineErrorCard(
                        message = deleteError.orEmpty(),
                        modifier =
                            Modifier
                                .padding(horizontal = 16.dp)
                                .padding(bottom = 8.dp),
                        onClose = viewModel::clearDeleteError,
                    )
                }

                PatchmonDetailHeroCard(
                    infoState = infoState,
                    statsState = statsState,
                    accent = accent,
                    modifier = Modifier.padding(horizontal = 16.dp),
                )

                LazyRow(
                    state = tabListState,
                    contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(tabs, key = { it.name }) { tab ->
                        FilterChip(
                            selected = selectedTab == tab,
                            onClick = { viewModel.selectTab(tab) },
                            label = { Text(tab.title(), maxLines = 1) },
                            leadingIcon = {
                                Icon(imageVector = tab.icon(), contentDescription = null, modifier = Modifier.size(16.dp))
                            },
                        )
                    }
                }

                AnimatedContent(
                    targetState = selectedTab,
                    modifier = Modifier.fillMaxSize(),
                    label = "patchmon_detail_tabs",
                    transitionSpec = {
                        val forward = targetState.ordinal >= initialState.ordinal
                        if (forward) {
                            (
                                slideInHorizontally(
                                    animationSpec = tween(240),
                                    initialOffsetX = { it / 6 },
                                ) + fadeIn(animationSpec = tween(180))
                            ).togetherWith(
                                slideOutHorizontally(
                                    animationSpec = tween(220),
                                    targetOffsetX = { -(it / 8) },
                                ) + fadeOut(animationSpec = tween(140)),
                            )
                        } else {
                            (
                                slideInHorizontally(
                                    animationSpec = tween(240),
                                    initialOffsetX = { -(it / 6) },
                                ) + fadeIn(animationSpec = tween(180))
                            ).togetherWith(
                                slideOutHorizontally(
                                    animationSpec = tween(220),
                                    targetOffsetX = { it / 8 },
                                ) + fadeOut(animationSpec = tween(140)),
                            )
                        }
                    },
                ) { tab ->
                    when (tab) {
                        PatchmonHostDetailViewModel.DetailTab.OVERVIEW ->
                            OverviewTab(
                                infoState = infoState,
                                statsState = statsState,
                                notesState = notesState,
                                integrationsState = integrationsState,
                            )
                        PatchmonHostDetailViewModel.DetailTab.SYSTEM -> SystemTab(systemState)
                        PatchmonHostDetailViewModel.DetailTab.NETWORK -> NetworkTab(networkState)
                        PatchmonHostDetailViewModel.DetailTab.PACKAGES ->
                            PackagesTab(
                                packagesState = packagesState,
                                updatesOnly = updatesOnly,
                                onToggleUpdatesOnly = viewModel::toggleUpdatesOnly,
                            )
                        PatchmonHostDetailViewModel.DetailTab.REPORTS -> ReportsTab(reportsState)
                        PatchmonHostDetailViewModel.DetailTab.AGENT -> AgentTab(agentQueueState)
                        PatchmonHostDetailViewModel.DetailTab.DOCKER -> DockerTab(integrationsState)
                        PatchmonHostDetailViewModel.DetailTab.NOTES -> NotesTab(notesState)
                    }
                }
            }
        }
    }

    if (showDeleteDialog) {
        AlertDialog(
            onDismissRequest = { showDeleteDialog = false },
            title = { Text(stringResource(R.string.patchmon_delete_title)) },
            text = { Text(stringResource(R.string.patchmon_delete_message, hostName)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        showDeleteDialog = false
                        viewModel.deleteHost()
                    },
                    enabled = !isDeleting,
                ) {
                    if (isDeleting) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                    } else {
                        Text(stringResource(R.string.delete), color = MaterialTheme.colorScheme.error)
                    }
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
}

@Composable
private fun PatchmonDetailHeroCard(
    infoState: UiState<PatchmonHostInfo>,
    statsState: UiState<PatchmonHostStats>,
    accent: Color,
    modifier: Modifier = Modifier,
) {
    val info = (infoState as? UiState.Success)?.data
    val stats = (statsState as? UiState.Success)?.data

    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier =
                Modifier
                    .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ServiceIcon(
                    type = ServiceType.PATCHMON,
                    size = 42.dp,
                    iconSize = 27.dp,
                    cornerRadius = 12.dp,
                )
                Spacer(modifier = Modifier.width(10.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text =
                            info?.friendlyName?.ifBlank { info.hostname }
                                ?: stringResource(R.string.patchmon_host_detail_title),
                        style = MaterialTheme.typography.titleLarge,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text =
                            listOf(info?.hostname, info?.ip)
                                .filterNotNull()
                                .filter { it.isNotBlank() }
                                .joinToString(" • "),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            if (stats != null) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    HeroMiniStat(
                        value = stats.securityUpdates.toString(),
                        label = stringResource(R.string.patchmon_security_updates),
                        color = (if (stats.securityUpdates > 0) StatusTone.Error else StatusTone.Ok).color,
                        modifier = Modifier.weight(1f),
                    )
                    HeroMiniStat(
                        value = stats.outdatedPackages.toString(),
                        label = stringResource(R.string.patchmon_packages_outdated),
                        color = (if (stats.outdatedPackages > 0) StatusTone.Warning else StatusTone.Ok).color,
                        modifier = Modifier.weight(1f),
                    )
                    HeroMiniStat(
                        value = stats.totalInstalledPackages.toString(),
                        label = stringResource(R.string.patchmon_packages_total),
                        color = accent,
                        modifier = Modifier.weight(1f),
                    )
                }
            } else if (statsState is UiState.Loading || statsState is UiState.Idle) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(18.dp),
                        strokeWidth = 2.dp,
                        color = accent,
                    )
                }
            }
        }
    }
}

@Composable
private fun HeroMiniStat(
    value: String,
    label: String,
    color: Color,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(8.dp).background(color, CircleShape))
            Text(value, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun InlineErrorCard(
    message: String,
    modifier: Modifier = Modifier,
    onClose: () -> Unit,
) {
    Notice(StatusTone.Error, message, modifier) {
        TextButton(onClick = onClose) { Text(stringResource(R.string.close)) }
    }
}

@Composable
private fun OverviewTab(
    infoState: UiState<PatchmonHostInfo>,
    statsState: UiState<PatchmonHostStats>,
    notesState: UiState<PatchmonNotesResponse>,
    integrationsState: UiState<PatchmonIntegrationsResponse>,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item {
            StateCard(infoState) { info ->
                MetricGridCard(
                    rows =
                        listOf(
                            Pair(stringResource(R.string.patchmon_detail_hostname), info.hostname),
                            Pair(stringResource(R.string.patchmon_detail_id), info.id),
                            Pair(
                                stringResource(R.string.patchmon_architecture),
                                listOf(info.osType, info.osVersion).filter { it.isNotBlank() }.joinToString(" "),
                            ),
                            Pair(stringResource(R.string.patchmon_detail_network), info.ip),
                            Pair(stringResource(R.string.patchmon_machine_id), info.machineId.orEmpty()),
                            Pair(stringResource(R.string.patchmon_agent_version), info.agentVersion.orEmpty()),
                        ),
                )
            }
        }

        item {
            StateCard(statsState) { stats ->
                StatsMatrix(
                    firstLabel = stringResource(R.string.patchmon_packages_total),
                    firstValue = stats.totalInstalledPackages.toString(),
                    secondLabel = stringResource(R.string.patchmon_packages_outdated),
                    secondValue = stats.outdatedPackages.toString(),
                    thirdLabel = stringResource(R.string.patchmon_security_updates),
                    thirdValue = stats.securityUpdates.toString(),
                    fourthLabel = stringResource(R.string.patchmon_repositories),
                    fourthValue = stats.totalRepos.toString(),
                )
            }
        }

        item {
            StateCard(integrationsState) { integrations ->
                val docker = integrations.integrations["docker"]
                Surface(
                    shape = PanelShape,
                    color = MaterialTheme.colorScheme.surfaceContainerLow,
                    border = panelBorder(),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(Icons.Default.Hub, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                            Text(
                                text = stringResource(R.string.patchmon_docker_integration),
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Text(
                            text =
                                if (docker?.enabled == true) {
                                    stringResource(R.string.patchmon_docker_enabled)
                                } else {
                                    stringResource(R.string.patchmon_docker_disabled)
                                },
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }

        item {
            StateCard(notesState) { notes ->
                val text = notes.notes?.trim().orEmpty()
                Surface(
                    shape = PanelShape,
                    color = MaterialTheme.colorScheme.surfaceContainerLow,
                    border = panelBorder(),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(Icons.AutoMirrored.Filled.Notes, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                            Text(
                                text = stringResource(R.string.patchmon_notes_title),
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Text(
                            text = text.ifBlank { stringResource(R.string.patchmon_notes_empty) },
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SystemTab(state: UiState<PatchmonHostSystem>) {
    StateScrollable(state) { system ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            MetricGridCard(
                rows =
                    listOf(
                        Pair(stringResource(R.string.patchmon_architecture), system.architecture.orEmpty()),
                        Pair(stringResource(R.string.patchmon_kernel_running), system.kernelVersion.orEmpty()),
                        Pair(stringResource(R.string.patchmon_kernel_installed), system.installedKernelVersion.orEmpty()),
                        Pair(stringResource(R.string.patchmon_uptime), system.systemUptime.orEmpty()),
                        Pair(stringResource(R.string.patchmon_cpu_model), system.cpuModel.orEmpty()),
                        Pair(stringResource(R.string.patchmon_cpu_cores), system.cpuCores?.toString().orEmpty()),
                        Pair(stringResource(R.string.patchmon_ram_installed), system.ramInstalled.orEmpty()),
                        Pair(stringResource(R.string.patchmon_swap_size), system.swapSize.orEmpty()),
                        Pair(
                            stringResource(R.string.patchmon_reboot_required),
                            if (system.needsReboot) (system.rebootReason ?: stringResource(R.string.yes)) else stringResource(R.string.no),
                        ),
                    ),
            )

            if (system.diskDetails.isNotEmpty()) {
                SectionHeader(
                    icon = Icons.Default.Memory,
                    title = stringResource(R.string.patchmon_disk_usage),
                )
                system.diskDetails.forEach { disk ->
                    Surface(
                        shape = PanelShape,
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        border = panelBorder(),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                text = disk.filesystem,
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = "${disk.used} / ${disk.size} (${disk.usePercent})",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (disk.mountedOn.isNotBlank()) {
                                Text(
                                    text = disk.mountedOn,
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NetworkTab(state: UiState<PatchmonHostNetwork>) {
    StateScrollable(state) { network ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            MetricGridCard(
                rows =
                    listOf(
                        Pair(stringResource(R.string.patchmon_ip_address), network.ip),
                        Pair(stringResource(R.string.patchmon_gateway), network.gatewayIp.orEmpty()),
                        Pair(stringResource(R.string.patchmon_dns_servers), network.dnsServers.joinToString(", ")),
                    ),
            )

            if (network.networkInterfaces.isNotEmpty()) {
                SectionHeader(
                    icon = Icons.Default.NetworkCheck,
                    title = stringResource(R.string.patchmon_network_interfaces),
                )
                network.networkInterfaces.forEach { iface ->
                    Surface(
                        shape = PanelShape,
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        border = panelBorder(),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                text = iface.name,
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = iface.ip.ifBlank { "—" },
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = iface.mac.ifBlank { "—" },
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PackagesTab(
    packagesState: UiState<PatchmonPackagesResponse>,
    updatesOnly: Boolean,
    onToggleUpdatesOnly: () -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item {
            Surface(
                shape = PanelShape,
                color = MaterialTheme.colorScheme.surfaceContainerLow,
                border = panelBorder(),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(10.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    FilterChip(
                        modifier = Modifier.weight(1f),
                        selected = updatesOnly,
                        onClick = { if (!updatesOnly) onToggleUpdatesOnly() },
                        label = {
                            Text(
                                text = stringResource(R.string.patchmon_updates_only),
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        },
                    )
                    FilterChip(
                        modifier = Modifier.weight(1f),
                        selected = !updatesOnly,
                        onClick = { if (updatesOnly) onToggleUpdatesOnly() },
                        label = {
                            Text(
                                text = stringResource(R.string.patchmon_show_all_packages),
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        },
                    )
                }
            }
        }

        item {
            StateCard(packagesState) { payload ->
                if (payload.packages.isEmpty()) {
                    EmptySectionCard(text = stringResource(R.string.patchmon_no_packages))
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        payload.packages.forEach { pkg ->
                            Surface(
                                shape = PanelShape,
                                color = MaterialTheme.colorScheme.surfaceContainerLow,
                                border = panelBorder(),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Column(
                                    modifier = Modifier.padding(12.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = pkg.name,
                                            style = MaterialTheme.typography.titleMedium,
                                            modifier = Modifier.weight(1f),
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        if (pkg.isSecurityUpdate) {
                                            StatusBadge(StatusTone.Error, stringResource(R.string.patchmon_security_chip))
                                        }
                                    }
                                    Text(
                                        text = "${pkg.currentVersion ?: "—"} → ${pkg.availableVersion ?: "—"}",
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    if (!pkg.description.isNullOrBlank()) {
                                        Text(
                                            text = pkg.description,
                                            style = MaterialTheme.typography.labelMedium,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 4,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ReportsTab(state: UiState<PatchmonReportsResponse>) {
    StateScrollable(state) { reports ->
        if (reports.reports.isEmpty()) {
            EmptySectionCard(text = stringResource(R.string.patchmon_no_reports))
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                reports.reports.forEach { report ->
                    Surface(
                        shape = PanelShape,
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        border = panelBorder(),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(
                                    imageVector = Icons.AutoMirrored.Filled.ViewList,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = report.date ?: report.id,
                                    style = MaterialTheme.typography.titleSmall,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                text = "${pluralStringResource(
                                    R.plurals.patchmon_report_updates_count,
                                    report.outdatedPackages,
                                    report.outdatedPackages,
                                )} • ${pluralStringResource(
                                    R.plurals.patchmon_report_security_count,
                                    report.securityUpdates,
                                    report.securityUpdates,
                                )}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (!report.errorMessage.isNullOrBlank()) {
                                Notice(StatusTone.Error, report.errorMessage)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AgentTab(state: UiState<PatchmonAgentQueueResponse>) {
    StateScrollable(state) { queue ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            StatsMatrix(
                firstLabel = stringResource(R.string.patchmon_queue_waiting),
                firstValue = queue.queueStatus.waiting.toString(),
                secondLabel = stringResource(R.string.patchmon_queue_active),
                secondValue = queue.queueStatus.active.toString(),
                thirdLabel = stringResource(R.string.patchmon_queue_delayed),
                thirdValue = queue.queueStatus.delayed.toString(),
                fourthLabel = stringResource(R.string.patchmon_queue_failed),
                fourthValue = queue.queueStatus.failed.toString(),
            )

            if (queue.jobHistory.isEmpty()) {
                EmptySectionCard(text = stringResource(R.string.patchmon_no_jobs))
            } else {
                queue.jobHistory.forEach { job ->
                    Surface(
                        shape = PanelShape,
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        border = panelBorder(),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.TaskAlt, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = job.jobName,
                                    style = MaterialTheme.typography.titleSmall,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                text = "${job.status} • ${job.createdAt ?: "—"}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (!job.errorMessage.isNullOrBlank()) {
                                Notice(StatusTone.Error, job.errorMessage)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DockerTab(state: UiState<PatchmonIntegrationsResponse>) {
    StateScrollable(state) { integrations ->
        val docker = integrations.integrations["docker"]
        if (docker == null) {
            EmptySectionCard(text = stringResource(R.string.patchmon_docker_missing))
        } else if (!docker.enabled) {
            EmptySectionCard(text = stringResource(R.string.patchmon_docker_disabled))
        } else {
            StatsMatrix(
                firstLabel = stringResource(R.string.patchmon_docker_containers),
                firstValue = (docker.containersCount ?: 0).toString(),
                secondLabel = stringResource(R.string.patchmon_docker_volumes),
                secondValue = (docker.volumesCount ?: 0).toString(),
                thirdLabel = stringResource(R.string.patchmon_docker_networks),
                thirdValue = (docker.networksCount ?: 0).toString(),
                fourthLabel = stringResource(R.string.patchmon_tab_docker),
                fourthValue = stringResource(R.string.patchmon_docker_enabled),
            )
        }
    }
}

@Composable
private fun NotesTab(state: UiState<PatchmonNotesResponse>) {
    StateScrollable(state) { notes ->
        val text = notes.notes?.trim().orEmpty()
        EmptySectionCard(
            text = if (text.isBlank()) stringResource(R.string.patchmon_notes_empty) else text,
            alignStart = true,
        )
    }
}

@Composable
private fun SectionHeader(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun StatsMatrix(
    firstLabel: String,
    firstValue: String,
    secondLabel: String,
    secondValue: String,
    thirdLabel: String,
    thirdValue: String,
    fourthLabel: String,
    fourthValue: String,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                MiniStatTile(label = firstLabel, value = firstValue, modifier = Modifier.weight(1f))
                MiniStatTile(label = secondLabel, value = secondValue, modifier = Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                MiniStatTile(label = thirdLabel, value = thirdValue, modifier = Modifier.weight(1f))
                MiniStatTile(label = fourthLabel, value = fourthValue, modifier = Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun MiniStatTile(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) = MetricTile(label = label, value = value.ifBlank { "—" }, modifier = modifier)

@Composable
private fun MetricGridCard(rows: List<Pair<String, String>>) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) {
            rows.forEachIndexed { index, row ->
                Column(
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(vertical = 7.dp),
                    verticalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    Text(
                        text = row.first,
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = row.second.ifBlank { "—" },
                        style = MaterialTheme.typography.bodyLarge,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 5,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (index < rows.lastIndex) {
                    HorizontalDivider(
                        color = MaterialTheme.colorScheme.outlineVariant,
                    )
                }
            }
        }
    }
}

@Composable
private fun EmptySectionCard(
    text: String,
    alignStart: Boolean = false,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(12.dp),
            textAlign = if (alignStart) TextAlign.Start else TextAlign.Center,
        )
    }
}

@Composable
private fun <T> StateScrollable(
    state: UiState<T>,
    content: @Composable (T) -> Unit,
) {
    StateCard(state) { value ->
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                content(value)
            }
        }
    }
}

@Composable
private fun <T> StateCard(
    state: UiState<T>,
    content: @Composable (T) -> Unit,
) {
    when (state) {
        is UiState.Loading, UiState.Idle -> {
            Box(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(24.dp),
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator(modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            }
        }
        is UiState.Error -> {
            Notice(StatusTone.Error, state.message, Modifier.padding(16.dp)) {
                TextButton(onClick = { state.retryAction?.invoke() }) {
                    Text(stringResource(R.string.retry))
                }
            }
        }
        UiState.Offline -> {
            EmptySectionCard(text = stringResource(R.string.error_server_unreachable))
        }
        is UiState.Success -> content(state.data)
    }
}

@Composable
private fun PatchmonHostDetailViewModel.DetailTab.title(): String =
    when (this) {
        PatchmonHostDetailViewModel.DetailTab.OVERVIEW -> stringResource(R.string.patchmon_tab_overview)
        PatchmonHostDetailViewModel.DetailTab.SYSTEM -> stringResource(R.string.patchmon_tab_system)
        PatchmonHostDetailViewModel.DetailTab.NETWORK -> stringResource(R.string.patchmon_tab_network)
        PatchmonHostDetailViewModel.DetailTab.PACKAGES -> stringResource(R.string.patchmon_tab_packages)
        PatchmonHostDetailViewModel.DetailTab.REPORTS -> stringResource(R.string.patchmon_tab_reports)
        PatchmonHostDetailViewModel.DetailTab.AGENT -> stringResource(R.string.patchmon_tab_agent)
        PatchmonHostDetailViewModel.DetailTab.DOCKER -> stringResource(R.string.patchmon_tab_docker)
        PatchmonHostDetailViewModel.DetailTab.NOTES -> stringResource(R.string.patchmon_tab_notes)
    }

private fun PatchmonHostDetailViewModel.DetailTab.icon(): ImageVector =
    when (this) {
        PatchmonHostDetailViewModel.DetailTab.OVERVIEW -> Icons.AutoMirrored.Filled.ViewList
        PatchmonHostDetailViewModel.DetailTab.SYSTEM -> Icons.Default.Memory
        PatchmonHostDetailViewModel.DetailTab.NETWORK -> Icons.Default.NetworkCheck
        PatchmonHostDetailViewModel.DetailTab.PACKAGES -> Icons.Default.Update
        PatchmonHostDetailViewModel.DetailTab.REPORTS -> Icons.Default.SyncAlt
        PatchmonHostDetailViewModel.DetailTab.AGENT -> Icons.Default.TaskAlt
        PatchmonHostDetailViewModel.DetailTab.DOCKER -> Icons.Default.Hub
        PatchmonHostDetailViewModel.DetailTab.NOTES -> Icons.AutoMirrored.Filled.Notes
    }
