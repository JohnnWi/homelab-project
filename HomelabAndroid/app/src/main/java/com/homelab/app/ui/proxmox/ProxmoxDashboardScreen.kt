package com.homelab.app.ui.proxmox

import android.widget.Toast
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.*
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.CapacityMeter
import com.homelab.app.ui.components.MeterRow
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePanelColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

private fun proxmoxCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToNode: (String) -> Unit,
    onNavigateToGuest: (String, Int, Boolean) -> Unit,
    onNavigateToStorage: (String, String) -> Unit,
    onNavigateToPool: (String) -> Unit,
    onNavigateToBackup: () -> Unit,
    onNavigateToFirewall: () -> Unit,
    onNavigateToHA: () -> Unit,
    onNavigateToClusterResources: () -> Unit,
    onNavigateToReplication: () -> Unit = {},
    onNavigateToCreate: () -> Unit = {},
    onNavigateToGlobalTasks: () -> Unit = {},
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    LaunchedEffect(viewModel) { viewModel.fetchAll() }
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val favoriteIds by viewModel.favoriteIds.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    val context = LocalContext.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    var searchQuery by rememberSaveable { mutableStateOf("") }
    var favoritesOnly by rememberSaveable { mutableStateOf(false) }

    fun String.matchesQuery(query: String): Boolean {
        if (query.isBlank()) return true
        val lower = query.lowercase()
        return this.lowercase().contains(lower)
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.service_proxmox)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = onNavigateToCreate) {
                        Icon(Icons.Default.Add, contentDescription = stringResource(R.string.proxmox_guest_create))
                    }
                    IconButton(onClick = { viewModel.pullToRefresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = uiState) {
                is UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchAll() },
                    )
                }
                is UiState.Success -> {
                    val data = state.data

                    val filteredNodes = data.nodes.filter { it.node.matchesQuery(searchQuery) }

                    val allVms = data.vmsByNode.flatMap { (node, vms) -> vms.map { it to node } }
                    val filteredVms =
                        allVms
                            .filter { (vm, node) ->
                                vm.displayName.matchesQuery(searchQuery) ||
                                    node.matchesQuery(searchQuery) ||
                                    vm.vmid.toString().contains(searchQuery)
                            }.let { list ->
                                if (favoritesOnly) {
                                    list.filter { (vm, node) ->
                                        favoriteIds.contains("$node-vm-${vm.vmid}")
                                    }
                                } else {
                                    list.sortedWith(
                                        compareByDescending<Pair<ProxmoxVM, String>> { (vm, node) ->
                                            favoriteIds.contains("$node-vm-${vm.vmid}")
                                        }.thenByDescending { (vm, _) -> vm.isRunning },
                                    )
                                }
                            }

                    val allLxcs = data.lxcsByNode.flatMap { (node, lxcs) -> lxcs.map { it to node } }
                    val filteredLxcs =
                        allLxcs
                            .filter { (lxc, node) ->
                                lxc.displayName.matchesQuery(searchQuery) ||
                                    node.matchesQuery(searchQuery) ||
                                    lxc.vmid.toString().contains(searchQuery)
                            }.let { list ->
                                if (favoritesOnly) {
                                    list.filter { (lxc, node) ->
                                        favoriteIds.contains("$node-lxc-${lxc.vmid}")
                                    }
                                } else {
                                    list.sortedWith(
                                        compareByDescending<Pair<ProxmoxLXC, String>> { (lxc, node) ->
                                            favoriteIds.contains("$node-lxc-${lxc.vmid}")
                                        }.thenByDescending { (lxc, _) -> lxc.isRunning },
                                    )
                                }
                            }

                    val filteredPools = data.pools.filter { it.poolid.matchesQuery(searchQuery) }

                    PullToRefreshBox(
                        isRefreshing = isRefreshing,
                        onRefresh = { viewModel.pullToRefresh() },
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        LazyVerticalGrid(
                            columns = GridCells.Fixed(2),
                            contentPadding = PaddingValues(16.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            if (data.missing.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) {
                                    Notice(
                                        StatusTone.Warning,
                                        stringResource(R.string.proxmox_partial_inventory, data.missing.joinToString()),
                                    )
                                }
                            }
                            // Instance Picker
                            if (instances.size > 1) {
                                item(span = { GridItemSpan(2) }) {
                                    ServiceInstancePicker(
                                        instances = instances,
                                        selectedInstanceId = viewModel.instanceId,
                                        onInstanceSelected = { instance ->
                                            onNavigateToInstance(instance.id)
                                        },
                                    )
                                }
                            }

                            // Search TextField
                            item(span = { GridItemSpan(2) }) {
                                OutlinedTextField(
                                    value = searchQuery,
                                    onValueChange = { searchQuery = it },
                                    modifier = Modifier.fillMaxWidth(),
                                    placeholder = {
                                        Text(
                                            stringResource(R.string.proxmox_search_placeholder),
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    },
                                    leadingIcon = {
                                        Icon(
                                            Icons.Default.Search,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    },
                                    trailingIcon = {
                                        if (searchQuery.isNotBlank()) {
                                            IconButton(onClick = { searchQuery = "" }) {
                                                Icon(Icons.Default.Close, contentDescription = stringResource(R.string.clear_search))
                                            }
                                        }
                                    },
                                    singleLine = true,
                                    shape = FieldShape,
                                    colors =
                                        OutlinedTextFieldDefaults.colors(
                                            focusedBorderColor = serviceColor,
                                            unfocusedBorderColor = StatusGray.copy(alpha = 0.3f),
                                        ),
                                    textStyle = LocalTextStyle.current.copy(fontSize = 13.sp),
                                )
                            }

                            // Favorites Filter Chip
                            item(span = { GridItemSpan(2) }) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    FilterChip(
                                        selected = favoritesOnly,
                                        onClick = { favoritesOnly = !favoritesOnly },
                                        label = {
                                            Text(
                                                stringResource(R.string.proxmox_favorites),
                                                style = MaterialTheme.typography.bodySmall,
                                            )
                                        },
                                        leadingIcon = {
                                            Icon(
                                                if (favoritesOnly) Icons.Default.Star else Icons.Outlined.StarOutline,
                                                contentDescription = null,
                                                modifier = Modifier.size(16.dp),
                                                tint = if (favoritesOnly) StatusOrange else MaterialTheme.colorScheme.onSurfaceVariant,
                                            )
                                        },
                                        colors =
                                            FilterChipDefaults.filterChipColors(
                                                selectedContainerColor = StatusOrange.copy(alpha = 0.15f),
                                                selectedLabelColor = StatusOrange,
                                                selectedLeadingIconColor = StatusOrange,
                                            ),
                                    )
                                    if (favoriteIds.isNotEmpty()) {
                                        Text(
                                            "${favoriteIds.size} pinned",
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            modifier = Modifier.align(Alignment.CenterVertically),
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    }
                                }
                            }

                            // Quick Nav: Backup & Firewall
                            item {
                                ActionTile(
                                    icon = Icons.Default.Backup,
                                    label = stringResource(R.string.proxmox_backup_jobs),
                                    onClick = onNavigateToBackup,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                ActionTile(
                                    icon = Icons.Default.Shield,
                                    label = stringResource(R.string.proxmox_firewall),
                                    onClick = onNavigateToFirewall,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                ActionTile(
                                    icon = Icons.Default.Group,
                                    label = stringResource(R.string.proxmox_ha),
                                    onClick = onNavigateToHA,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                ActionTile(
                                    icon = Icons.Default.Dns,
                                    label = stringResource(R.string.proxmox_cluster_resources),
                                    onClick = onNavigateToClusterResources,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                ActionTile(
                                    icon = Icons.Default.Sync,
                                    label = stringResource(R.string.proxmox_replication),
                                    onClick = onNavigateToReplication,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                ActionTile(
                                    icon = Icons.Default.Timeline,
                                    label = stringResource(R.string.proxmox_cluster_tasks),
                                    onClick = onNavigateToGlobalTasks,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }

                            // Version Card
                            item(span = { GridItemSpan(2) }) {
                                PanelCard {
                                    Row(
                                        Modifier.padding(16.dp).fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Column {
                                            Text(
                                                stringResource(R.string.proxmox_dashboard),
                                                style = MaterialTheme.typography.titleLarge,
                                            )
                                            Text(
                                                "v${data.version.version ?: "?"} (${data.version.release ?: "?"})",
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                style = MaterialTheme.typography.bodySmall,
                                            )
                                        }
                                        StatusBadge(
                                            if (data.onlineNodes == data.nodes.size) StatusTone.Ok else StatusTone.Error,
                                            "${data.onlineNodes}/${data.nodes.size} ${if (data.onlineNodes == 1) {
                                                stringResource(
                                                    R.string.proxmox_node,
                                                )
                                            } else {
                                                stringResource(R.string.proxmox_nodes_lower)
                                            }}",
                                        )
                                    }
                                }
                            }

                            // Quick Stats
                            item {
                                MetricTile(
                                    label = stringResource(R.string.proxmox_vms),
                                    value = "${data.runningVMs}/${data.totalVMs}",
                                    icon = Icons.Default.Computer,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            item {
                                MetricTile(
                                    label = stringResource(R.string.proxmox_containers),
                                    value = "${data.runningLXCs}/${data.totalLXCs}",
                                    icon = Icons.Default.Storage,
                                    tint = serviceColor,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }

                            // Nodes
                            if (filteredNodes.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) {
                                    SectionHeader(stringResource(R.string.proxmox_nodes))
                                }
                                items(filteredNodes, key = { it.node }) { node ->
                                    PanelCard(
                                        onClick = { onNavigateToNode(node.node) },
                                    ) {
                                        Column(Modifier.padding(12.dp)) {
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Icon(
                                                    Icons.Default.Dns,
                                                    contentDescription = null,
                                                    tint = if (node.isOnline) serviceColor else StatusGray,
                                                    modifier = Modifier.size(24.dp),
                                                )
                                                Spacer(Modifier.width(8.dp))
                                                Column(Modifier.weight(1f)) {
                                                    Text(node.node, style = MaterialTheme.typography.labelLarge)
                                                    Text(
                                                        "${node.formattedUptime} uptime",
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        style = MaterialTheme.typography.bodySmall,
                                                    )
                                                }
                                                StatusMark(
                                                    if (node.isOnline) StatusTone.Ok else StatusTone.Error,
                                                    stringResource(
                                                        if (node.isOnline) R.string.home_status_online else R.string.home_status_offline,
                                                    ),
                                                )
                                            }
                                            Spacer(Modifier.height(8.dp))
                                            MeterRow(stringResource(R.string.proxmox_cpu), node.cpuPercent, accent = serviceColor)
                                            Spacer(Modifier.height(4.dp))
                                            MeterRow(stringResource(R.string.proxmox_ram), node.memPercent, accent = serviceColor)
                                        }
                                    }
                                }
                            }

                            // VMs
                            if (filteredVms.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) {
                                    SectionHeader(stringResource(R.string.proxmox_vms))
                                }
                                items(filteredVms, key = { it.first.vmid }) { (vm, node) ->
                                    GuestCard(
                                        vm = vm,
                                        node = node,
                                        isQemu = true,
                                        color = serviceColor,
                                        isDark = isDark,
                                        isFavorite =
                                            favoriteIds
                                                .contains(
                                                    "$node-vm-${vm.vmid}",
                                                ),
                                        onAction = { action ->
                                            viewModel.performAction(action, node, vm.vmid, true)
                                        },
                                        onNavigate = {
                                            onNavigateToGuest(
                                                node,
                                                vm.vmid,
                                                true,
                                            )
                                        },
                                        snackbarHostState = snackbarHostState,
                                        context = context,
                                        scope = scope,
                                    )
                                }
                            }

                            // LXCs
                            if (filteredLxcs.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) {
                                    SectionHeader(stringResource(R.string.proxmox_containers))
                                }
                                items(filteredLxcs, key = { it.first.vmid }) { (lxc, node) ->
                                    GuestCard(
                                        vm = null,
                                        lxc = lxc,
                                        node = node,
                                        isQemu = false,
                                        color = serviceColor,
                                        isDark = isDark,
                                        isFavorite =
                                            favoriteIds
                                                .contains(
                                                    "$node-lxc-${lxc.vmid}",
                                                ),
                                        onAction = { action ->
                                            viewModel.performAction(action, node, lxc.vmid, false)
                                        },
                                        onNavigate = {
                                            onNavigateToGuest(
                                                node,
                                                lxc.vmid,
                                                false,
                                            )
                                        },
                                        snackbarHostState = snackbarHostState,
                                        context = context,
                                        scope = scope,
                                    )
                                }
                            }

                            if (searchQuery.isBlank() && !favoritesOnly && data.capacityRows.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) { SectionHeader(stringResource(R.string.proxmox_storage)) }
                                items(data.capacityRows, span = { GridItemSpan(2) }) { (node, disk) ->
                                    val context = androidx.compose.ui.platform.LocalContext.current
                                    val total =
                                        disk.total?.let {
                                            android.text.format.Formatter
                                                .formatFileSize(context, it)
                                        }
                                    val used =
                                        disk.used?.let {
                                            android.text.format.Formatter
                                                .formatFileSize(context, it)
                                        }
                                    val fraction = disk.used?.let { u -> disk.total?.takeIf { it > 0 }?.let { u.toFloat() / it } }
                                    PanelCard(
                                        onClick = if (disk.isActive) ({ onNavigateToStorage(node, disk.storage) }) else null,
                                    ) {
                                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                                Text(
                                                    "$node / ${disk.storage}",
                                                    modifier = Modifier.weight(1f),
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis,
                                                    style = MaterialTheme.typography.titleSmall,
                                                )
                                                Text(
                                                    "${used ?: "—"} / ${total ?: "—"}",
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    style = MaterialTheme.typography.bodySmall,
                                                )
                                            }
                                            if (fraction != null) CapacityMeter(fraction, accent = serviceColor)
                                        }
                                    }
                                }
                            }

                            // Pools
                            if (filteredPools.isNotEmpty()) {
                                item(span = { GridItemSpan(2) }) {
                                    SectionHeader(stringResource(R.string.proxmox_pools))
                                }
                                items(filteredPools, key = { it.poolid }) { pool ->
                                    PanelCard(
                                        onClick = { onNavigateToPool(pool.poolid) },
                                    ) {
                                        Column(Modifier.padding(12.dp)) {
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Icon(Icons.Default.Folder, contentDescription = null, tint = serviceColor)
                                                Spacer(Modifier.width(8.dp))
                                                Text(
                                                    pool.poolid,
                                                    modifier = Modifier.weight(1f),
                                                    style = MaterialTheme.typography.labelLarge,
                                                )
                                            }
                                            if (!pool.comment.isNullOrBlank()) {
                                                Text(
                                                    pool.comment,
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    maxLines = 2,
                                                    overflow = TextOverflow.Ellipsis,
                                                    style = MaterialTheme.typography.bodySmall,
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // Empty search result
                            if (searchQuery.isNotBlank() && filteredNodes.isEmpty() && filteredVms.isEmpty() && filteredLxcs.isEmpty() &&
                                filteredPools.isEmpty()
                            ) {
                                item(span = { GridItemSpan(2) }) {
                                    StateMessage(Icons.Default.Search, stringResource(R.string.proxmox_no_results, searchQuery))
                                }
                            }
                        }
                    }
                }
                else -> {
                    LoadingScreen()
                }
            }
        }
    }
}

@Composable
private fun GuestCard(
    vm: ProxmoxVM?,
    lxc: ProxmoxLXC? = null,
    node: String,
    isQemu: Boolean,
    color: Color,
    isDark: Boolean,
    isFavorite: Boolean = false,
    onAction: (ProxmoxGuestAction) -> Unit,
    onNavigate: () -> Unit,
    snackbarHostState: SnackbarHostState,
    context: android.content.Context,
    scope: CoroutineScope,
) {
    val name = vm?.displayName ?: lxc?.displayName ?: stringResource(R.string.proxmox_unknown_status)
    val isRunning = vm?.isRunning ?: (lxc?.isRunning ?: false)
    val isStopped = vm?.isStopped ?: (lxc?.isStopped ?: false)
    val cpuPercent = vm?.cpuPercent ?: (lxc?.cpuPercent ?: 0.0)
    val memPercent = vm?.memPercent ?: (lxc?.memPercent ?: 0.0)
    val vmid = vm?.vmid ?: (lxc?.vmid ?: 0)

    var showMenu by remember { mutableStateOf(false) }
    val actionLabel =
        when {
            isStopped -> stringResource(R.string.proxmox_start)
            isRunning -> stringResource(R.string.proxmox_actions)
            else -> null
        }

    PanelCard(
        modifier =
            Modifier
                .combinedClickable(
                    onClick = { onNavigate() },
                    onLongClick = { if (actionLabel != null) showMenu = true },
                ),
    ) {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    if (isQemu) Icons.Default.Computer else Icons.Default.Storage,
                    contentDescription = null,
                    tint = if (isRunning) color else StatusGray,
                    modifier = Modifier.size(18.dp),
                )
                Spacer(Modifier.width(6.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            name,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.labelMedium,
                        )
                        if (isFavorite) {
                            Spacer(Modifier.width(4.dp))
                            Icon(
                                Icons.Default.Star,
                                contentDescription = null,
                                tint = StatusOrange,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                    }
                    Text(
                        "#$vmid • $node",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                StatusDot(
                    tone =
                        if (isRunning) {
                            StatusTone.Ok
                        } else if (isStopped) {
                            StatusTone.Unknown
                        } else {
                            StatusTone.Warning
                        },
                    label =
                        stringResource(
                            if (isRunning) {
                                R.string.proxmox_running
                            } else if (isStopped) {
                                R.string.proxmox_stopped
                            } else {
                                R.string.proxmox_unknown_status
                            },
                        ),
                )
            }
            Spacer(Modifier.height(6.dp))
            MeterRow(stringResource(R.string.proxmox_cpu), cpuPercent, accent = color)
            Spacer(Modifier.height(2.dp))
            MeterRow(stringResource(R.string.proxmox_ram), memPercent, accent = color)

            if (actionLabel != null) {
                Spacer(Modifier.height(6.dp))
                TextButton(
                    onClick = { showMenu = true },
                    modifier = Modifier.fillMaxWidth(),
                    contentPadding = PaddingValues(4.dp),
                ) {
                    Text(actionLabel, color = color, style = MaterialTheme.typography.labelSmall)
                }
            }
        }
    }

    if (showMenu) {
        DropdownMenu(
            expanded = true,
            onDismissRequest = { showMenu = false },
        ) {
            val startSent = stringResource(R.string.proxmox_start_sent)
            if (isStopped) {
                DropdownMenuItem(
                    text = { Text(startSent, color = StatusGreen) },
                    onClick = {
                        showMenu = false
                        onAction(ProxmoxGuestAction.START)
                        launchSnackbar(snackbarHostState, startSent, scope)
                    },
                    leadingIcon = { Icon(Icons.Default.PlayArrow, contentDescription = null, tint = StatusGreen) },
                )
            } else {
                val shutdownSent = stringResource(R.string.proxmox_shutdown_sent)
                val stopSent = stringResource(R.string.proxmox_stop_sent)
                val rebootSent = stringResource(R.string.proxmox_reboot_sent)
                DropdownMenuItem(
                    text = { Text(shutdownSent) },
                    onClick = {
                        showMenu = false
                        onAction(ProxmoxGuestAction.SHUTDOWN)
                        launchSnackbar(snackbarHostState, shutdownSent, scope)
                    },
                    leadingIcon = { Icon(Icons.Default.PowerSettingsNew, contentDescription = null) },
                )
                DropdownMenuItem(
                    text = { Text(stopSent, color = StatusRed) },
                    onClick = {
                        showMenu = false
                        onAction(ProxmoxGuestAction.STOP)
                        launchSnackbar(snackbarHostState, stopSent, scope)
                    },
                    leadingIcon = { Icon(Icons.Default.Stop, contentDescription = null, tint = StatusRed) },
                )
                DropdownMenuItem(
                    text = { Text(rebootSent) },
                    onClick = {
                        showMenu = false
                        onAction(ProxmoxGuestAction.REBOOT)
                        launchSnackbar(snackbarHostState, rebootSent, scope)
                    },
                    leadingIcon = { Icon(Icons.Default.RestartAlt, contentDescription = null) },
                )
            }
        }
    }
}

private fun launchSnackbar(
    snackbarHostState: SnackbarHostState,
    message: String,
    scope: CoroutineScope,
) {
    scope.launch {
        snackbarHostState.showSnackbar(message)
    }
}
