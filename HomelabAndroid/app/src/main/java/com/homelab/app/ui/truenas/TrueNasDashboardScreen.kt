package com.homelab.app.ui.truenas

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CloudQueue
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.WarningAmber
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.TrueNasAlert
import com.homelab.app.data.repository.TrueNasDashboardSnapshot
import com.homelab.app.data.repository.TrueNasDisk
import com.homelab.app.data.repository.TrueNasPool
import com.homelab.app.data.repository.TrueNasServiceStatus
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.CapacityFigures
import com.homelab.app.ui.components.CapacityMeter
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrueNasDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: TrueNasViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.TRUENAS.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_truenas),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }, enabled = !isRefreshing) {
                        if (isRefreshing) {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = accent)
                        } else {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(trueNasBrush(accent))
                    .padding(paddingValues),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error ->
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) },
                    )
                UiState.Offline ->
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                    )
                is UiState.Success ->
                    TrueNasContent(
                        data = state.data,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        onInstanceSelected = {
                            viewModel.setPreferredInstance(it.id)
                            onNavigateToInstance(it.id)
                        },
                    )
            }
        }
    }
}

@Composable
private fun TrueNasContent(
    data: TrueNasDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(Spacing.l),
        verticalArrangement = Arrangement.spacedBy(Spacing.m),
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.truenas_instance_label),
            )
        }

        item { TrueNasHero(data) }
        if (!data.poolsFailed) item { TrueNasStorageOverview(data) }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
                MetricTile(
                    label = stringResource(R.string.truenas_healthy_pools),
                    value = if (data.poolsFailed) "—" else "${data.healthyPoolCount}/${data.pools.size}",
                    icon = Icons.Default.Storage,
                    modifier = Modifier.weight(1f),
                    tint = ServiceType.TRUENAS.primaryColor,
                )
                MetricTile(
                    label = stringResource(R.string.truenas_running_services),
                    value = if (data.servicesFailed) "—" else "${data.runningServiceCount}/${data.services.size}",
                    icon = Icons.Default.Dns,
                    modifier = Modifier.weight(1f),
                    tint = ServiceType.TRUENAS.primaryColor,
                )
            }
        }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
                MetricTile(
                    label = stringResource(R.string.truenas_disks),
                    value = if (data.disksFailed) "—" else data.disks.size.toString(),
                    icon = Icons.Default.Memory,
                    modifier = Modifier.weight(1f),
                    tint = ServiceType.TRUENAS.primaryColor,
                )
                MetricTile(
                    label = stringResource(R.string.truenas_alerts),
                    value = if (data.alertsFailed) "—" else data.alerts.size.toString(),
                    icon = Icons.Default.WarningAmber,
                    modifier = Modifier.weight(1f),
                    tint = if (!data.alertsFailed && data.alerts.isEmpty()) StatusGreen else StatusOrange,
                )
            }
        }

        item {
            if (data.poolsFailed) {
                TrueNasCard(
                    title = stringResource(R.string.truenas_pools),
                ) { StatusBadge(StatusTone.Warning, stringResource(R.string.error)) }
            } else {
                TrueNasPoolsSection(data.pools)
            }
        }
        item { TrueNasSharesAndWorkloads(data) }
        item {
            if (data.servicesFailed) {
                TrueNasCard(
                    title = stringResource(R.string.truenas_services),
                ) { StatusBadge(StatusTone.Warning, stringResource(R.string.error)) }
            } else {
                TrueNasServicesSection(data.services)
            }
        }
        item {
            if (data.disksFailed) {
                TrueNasCard(
                    title = stringResource(R.string.truenas_disks),
                ) { StatusBadge(StatusTone.Warning, stringResource(R.string.error)) }
            } else {
                TrueNasDisksSection(data.disks)
            }
        }
        item {
            if (data.alertsFailed) {
                TrueNasCard(
                    title = stringResource(R.string.truenas_alerts),
                ) { StatusBadge(StatusTone.Warning, stringResource(R.string.error)) }
            } else {
                TrueNasAlertsSection(data.alerts)
            }
        }
    }
}

@Composable
private fun TrueNasHero(data: TrueNasDashboardSnapshot) {
    val context = LocalContext.current
    TrueNasCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ServiceIcon(type = ServiceType.TRUENAS, size = 60.dp, iconSize = 42.dp, cornerRadius = 16.dp)
            Spacer(modifier = Modifier.width(14.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = data.system.hostname ?: stringResource(R.string.service_truenas),
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = data.system.version ?: stringResource(R.string.truenas_version),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        Spacer(modifier = Modifier.height(Spacing.m))

        KeyValueRow(stringResource(R.string.truenas_product), data.system.product ?: "-")
        KeyValueRow(
            stringResource(R.string.truenas_memory),
            data.system.physicalMemoryBytes?.let { ResourceFormatters.formatBytes(it, context) } ?: "-",
        )
        KeyValueRow(stringResource(R.string.truenas_uptime), data.system.uptimeSeconds?.let(::formatUptime) ?: "-")
    }
}

@Composable
private fun TrueNasStorageOverview(data: TrueNasDashboardSnapshot) {
    val context = LocalContext.current
    val total = data.totalStorageBytes
    val used = data.usedStorageBytes.coerceAtLeast(0.0)
    val available = (total - used).coerceAtLeast(0.0)
    val fraction = if (total > 0.0) (used / total).coerceIn(0.0, 1.0).toFloat() else 0f

    TrueNasCard(title = stringResource(R.string.truenas_storage_used), icon = Icons.Default.Storage) {
        CapacityFigures(
            used = ResourceFormatters.formatBytes(used, context),
            total = ResourceFormatters.formatBytes(total, context),
            fraction = fraction,
            accent = ServiceType.TRUENAS.primaryColor,
        )
        Spacer(modifier = Modifier.height(Spacing.s))
        Row(horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
            Text(
                text = stringResource(R.string.truenas_used) + ": " + ResourceFormatters.formatBytes(used, context),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = stringResource(R.string.truenas_available) + ": " + ResourceFormatters.formatBytes(available, context),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun TrueNasPoolsSection(pools: List<TrueNasPool>) {
    TrueNasCard(title = stringResource(R.string.truenas_pools), icon = Icons.Default.Storage) {
        if (pools.isEmpty()) {
            PanelNote(stringResource(R.string.truenas_no_pools))
        } else {
            pools.forEachIndexed { index, pool ->
                if (index > 0) Spacer(modifier = Modifier.height(Spacing.l))
                TrueNasPoolRow(pool)
            }
        }
    }
}

@Composable
private fun TrueNasPoolRow(pool: TrueNasPool) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(pool.name, style = MaterialTheme.typography.titleSmall)
            }
            StatusBadge(if (pool.healthy) StatusTone.Ok else StatusTone.Warning, pool.status)
        }
        CapacityMeter(fraction = pool.usedFraction, accent = ServiceType.TRUENAS.primaryColor)
        Row(horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
            Text(
                text = stringResource(R.string.truenas_used) + ": " + ResourceFormatters.formatBytes(pool.usedBytes, context),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = stringResource(R.string.truenas_available) + ": " + ResourceFormatters.formatBytes(pool.freeBytes, context),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun TrueNasSharesAndWorkloads(data: TrueNasDashboardSnapshot) {
    TrueNasCard(title = stringResource(R.string.truenas_shares), icon = Icons.Default.CloudQueue) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), modifier = Modifier.fillMaxWidth()) {
            MetricTile(stringResource(R.string.truenas_smb), data.shares.smb.toString(), Modifier.weight(1f))
            MetricTile(stringResource(R.string.truenas_nfs), data.shares.nfs.toString(), Modifier.weight(1f))
            MetricTile(stringResource(R.string.truenas_iscsi), data.shares.iscsi.toString(), Modifier.weight(1f))
        }
        Spacer(modifier = Modifier.height(Spacing.s))
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), modifier = Modifier.fillMaxWidth()) {
            MetricTile(stringResource(R.string.truenas_apps), "${data.workloads.runningApps}/${data.workloads.apps}", Modifier.weight(1f))
            MetricTile(
                stringResource(R.string.truenas_virtual_machines),
                "${data.workloads.runningVirtualMachines}/${data.workloads.virtualMachines}",
                Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun TrueNasServicesSection(services: List<TrueNasServiceStatus>) {
    TrueNasCard(title = stringResource(R.string.truenas_services), icon = Icons.Default.Dns) {
        if (services.isEmpty()) {
            PanelNote(stringResource(R.string.no_data))
        } else {
            PanelRows(services.take(8)) { service ->
                PanelRow(
                    title = service.name,
                    trailing = {
                        if (service.isRunning) {
                            StatusMark(StatusTone.Ok, stringResource(R.string.truenas_running))
                        } else {
                            StatusMark(StatusTone.Unknown, service.state.lowercase())
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun TrueNasDisksSection(disks: List<TrueNasDisk>) {
    TrueNasCard(title = stringResource(R.string.truenas_disks), icon = Icons.Default.Memory) {
        if (disks.isEmpty()) {
            PanelNote(stringResource(R.string.truenas_no_disks))
        } else {
            PanelRows(disks.take(8)) { disk -> TrueNasDiskRow(disk) }
        }
    }
}

@Composable
private fun TrueNasDiskRow(disk: TrueNasDisk) {
    val context = LocalContext.current
    PanelRow(
        title = disk.name,
        detail = listOfNotNull(disk.model, disk.serial).joinToString(" - ").ifBlank { disk.status.orEmpty() },
        trailing = {
            Text(
                text = disk.sizeBytes?.let { ResourceFormatters.formatBytes(it, context) } ?: "-",
                style = MaterialTheme.typography.labelLarge,
            )
        },
    )
}

@Composable
private fun TrueNasAlertsSection(alerts: List<TrueNasAlert>) {
    TrueNasCard(title = stringResource(R.string.truenas_alerts), icon = Icons.Default.Security) {
        if (alerts.isEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StatusGreen, modifier = Modifier.size(20.dp))
                Spacer(modifier = Modifier.width(10.dp))
                Text(stringResource(R.string.truenas_no_alerts), color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            PanelRows(alerts.take(4)) { alert ->
                Row(verticalAlignment = Alignment.Top, modifier = Modifier.padding(vertical = Spacing.s)) {
                    Icon(
                        Icons.Default.ErrorOutline,
                        contentDescription = null,
                        tint = alertColor(alert.level),
                        modifier = Modifier.size(20.dp),
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(alert.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(
                            alert.message,
                            style = MaterialTheme.typography.bodySmall,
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

@Composable
private fun TrueNasCard(
    title: String? = null,
    icon: ImageVector? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    HomelabPanel(title = title, icon = icon, accent = ServiceType.TRUENAS.primaryColor, contentSpacing = 0.dp, content = content)
}

@Composable
private fun trueNasBrush(accent: Color): Brush = servicePageBrush(isThemeDark(), accent)

@Composable
private fun alertColor(level: String): Color =
    when (level.lowercase()) {
        "critical", "error", "alert" -> StatusRed
        "warning", "warn" -> StatusOrange
        else -> StatusGreen
    }

private fun formatUptime(seconds: Long): String {
    val days = seconds / 86_400
    val hours = (seconds % 86_400) / 3_600
    val minutes = (seconds % 3_600) / 60
    return when {
        days > 0 -> "${days}d ${hours}h"
        hours > 0 -> "${hours}h ${minutes}m"
        else -> "${minutes}m"
    }
}
