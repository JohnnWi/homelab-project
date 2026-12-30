package com.homelab.app.ui.proxmox
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxClusterResource
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.loadColor
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusPurple
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePanelColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.launch

private fun proxmoxCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@Composable
private fun resourceTypeColor(resource: ProxmoxClusterResource): Color =
    when {
        resource.isNode -> StatusBlue
        resource.isQemu -> StatusPurple
        resource.isLXC -> StatusGreen
        resource.isStorage -> StatusOrange
        else -> StatusGray
    }

private fun resourceIcon(resource: ProxmoxClusterResource): androidx.compose.ui.graphics.vector.ImageVector =
    when {
        resource.isNode -> Icons.Default.Dns
        resource.isQemu -> Icons.Default.Computer
        resource.isLXC -> Icons.Default.Storage
        resource.isStorage -> Icons.Default.SdStorage
        else -> Icons.AutoMirrored.Filled.HelpOutline
    }

private fun resourceTypeLabel(resource: ProxmoxClusterResource): String =
    when {
        resource.isNode -> "Node"
        resource.isQemu -> "VM"
        resource.isLXC -> "Container"
        resource.isStorage -> "Storage"
        else -> resource.type ?: "Unknown"
    }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxClusterResourcesScreen(
    onNavigateBack: () -> Unit,
    onNavigateToNode: (String) -> Unit = {},
    onNavigateToGuest: (String, Int, Boolean) -> Unit = { _, _, _ -> },
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val clusterResourcesState by viewModel.clusterResourcesState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        viewModel.fetchClusterResources()
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchClusterResources()
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_cluster_resources)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { refresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = { refresh() },
            modifier = Modifier.fillMaxSize().padding(padding),
        ) {
            when (val state = clusterResourcesState) {
                is UiState.Idle, is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { refresh() },
                    )
                }
                is UiState.Success -> {
                    val resources = state.data.associateBy { it.inventoryKey() }.values
                    if (resources.isEmpty()) {
                        StateMessage(
                            icon = Icons.Default.Dns,
                            title = stringResource(R.string.proxmox_no_cluster_resources),
                        )
                    } else {
                        // Group by type
                        val grouped = resources.groupBy { resourceTypeLabel(it) }
                        val typeOrder = listOf("Node", "VM", "Container", "Storage")
                        val sortedTypes =
                            typeOrder.filter { it in grouped.keys } +
                                (grouped.keys - typeOrder.toSet()).sorted()

                        LazyColumn(
                            contentPadding = PaddingValues(16.dp),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            sortedTypes.forEach { type ->
                                val items = grouped[type] ?: emptyList()
                                item {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            val typeColor =
                                                when (type) {
                                                    "Node" -> StatusBlue
                                                    "VM" -> StatusPurple
                                                    "Container" -> StatusGreen
                                                    "Storage" -> StatusOrange
                                                    else -> StatusGray
                                                }
                                            Icon(
                                                imageVector =
                                                    when (type) {
                                                        "Node" -> Icons.Default.Dns
                                                        "VM" -> Icons.Default.Computer
                                                        "Container" -> Icons.Default.Storage
                                                        "Storage" -> Icons.Default.SdStorage
                                                        else -> Icons.AutoMirrored.Filled.HelpOutline
                                                    },
                                                contentDescription = null,
                                                tint = typeColor,
                                                modifier = Modifier.size(18.dp),
                                            )
                                            Spacer(Modifier.width(6.dp))
                                            Text(
                                                text =
                                                    when (type) {
                                                        "Node" -> stringResource(R.string.proxmox_node)
                                                        "Storage" -> stringResource(R.string.proxmox_storage)
                                                        "Container" -> stringResource(R.string.proxmox_container_label)
                                                        "Unknown" -> stringResource(R.string.proxmox_unknown_status)
                                                        else -> type
                                                    } + " (${items.size})",
                                                style = MaterialTheme.typography.labelLarge,
                                            )
                                        }
                                        // Summary
                                        val runningCount = items.count { it.isRunning }
                                        if (runningCount > 0 && type != "Storage" && type != "Node") {
                                            Text(
                                                "$runningCount/${items.size} running",
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                style = MaterialTheme.typography.bodySmall,
                                            )
                                        }
                                    }
                                }

                                items(items, key = { it.inventoryKey() }) { resource ->
                                    ClusterResourceCard(
                                        resource = resource,
                                        color = resourceTypeColor(resource),
                                        isDark = isDark,
                                        onNavigateToNode = onNavigateToNode,
                                        onNavigateToGuest = onNavigateToGuest,
                                    )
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
private fun ClusterResourceCard(
    resource: ProxmoxClusterResource,
    color: Color,
    isDark: Boolean,
    onNavigateToNode: (String) -> Unit,
    onNavigateToGuest: (String, Int, Boolean) -> Unit,
) {
    val onClick: (() -> Unit)? =
        when {
            resource.isNode && resource.node != null -> {
                { onNavigateToNode(resource.node!!) }
            }
            resource.isQemu && resource.node != null && resource.vmid != null -> {
                { onNavigateToGuest(resource.node!!, resource.vmid!!, true) }
            }
            resource.isLXC && resource.node != null && resource.vmid != null -> {
                { onNavigateToGuest(resource.node!!, resource.vmid!!, false) }
            }
            else -> null
        }

    PanelCard(onClick = onClick) {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                imageVector = resourceIcon(resource),
                contentDescription = null,
                tint = if (resource.isRunning) color else StatusGray,
                modifier = Modifier.size(22.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text =
                        resource.name ?: resource.storage ?: resource.node ?: resource.vmid?.toString()
                            ?: stringResource(R.string.proxmox_unknown_status),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.labelMedium,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val typeLabel = resourceTypeLabel(resource)
                    Text(
                        typeLabel,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (resource.vmid != null) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "#${resource.vmid}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    if (resource.node != null && !resource.isNode) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            stringResource(R.string.proxmox_on_node, resource.node.toString()),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                StatusDot(if (resource.isRunning) StatusTone.Ok else StatusTone.Unknown)
                if (resource.cpu != null || resource.mem != null) {
                    Spacer(Modifier.height(4.dp))
                    if (resource.cpu != null) {
                        Text(
                            "${stringResource(R.string.proxmox_cpu)}: ${String.format("%.0f", resource.cpuPercent)}%",
                            color = loadColor((resource.cpuPercent / 100).toFloat(), MaterialTheme.colorScheme.onSurface),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    if (resource.mem != null && resource.maxmem != null && resource.maxmem > 0) {
                        Text(
                            "${stringResource(R.string.proxmox_ram)}: ${String.format("%.0f", resource.memPercent)}%",
                            color = loadColor((resource.memPercent / 100).toFloat(), MaterialTheme.colorScheme.onSurface),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                if (!resource.hastate.isNullOrBlank()) {
                    Spacer(Modifier.height(2.dp))
                    Text(
                        "HA: ${resource.hastate}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

private fun ProxmoxClusterResource.inventoryKey(): String =
    when {
        isStorage -> "storage/$node/${storage ?: id}"
        isQemu || isLXC -> "$type/${vmid ?: id}"
        else -> id ?: "$type/$node/$name"
    }
