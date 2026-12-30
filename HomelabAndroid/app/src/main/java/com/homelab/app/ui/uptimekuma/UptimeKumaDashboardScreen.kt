package com.homelab.app.ui.uptimekuma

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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material.icons.filled.Visibility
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.UptimeKumaDashboardData
import com.homelab.app.data.repository.UptimeKumaMonitor
import com.homelab.app.data.repository.UptimeKumaMonitorStatus
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.StatusRail
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat
import kotlin.math.roundToInt

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UptimeKumaDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: UptimeKumaViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.UPTIME_KUMA.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_uptime_kuma),
                        style = MaterialTheme.typography.headlineSmall,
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
                    .background(servicePageBrush(isThemeDark(), accent))
                    .padding(paddingValues),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) },
                    )
                }
                UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    UptimeKumaContent(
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
}

@Composable
private fun UptimeKumaContent(
    data: UptimeKumaDashboardData,
    instances: List<ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (ServiceInstance) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.uptime_kuma_instance_label),
            )
        }

        item { UptimeKumaHero(data) }
        item { UptimeKumaStatusCard(data) }

        if (data.monitors.isEmpty()) {
            item { EmptyUptimeKumaCard() }
        } else {
            items(data.monitors, key = { it.id }) { monitor ->
                UptimeKumaMonitorCard(monitor)
            }
        }
    }
}

@Composable
private fun UptimeKumaHero(data: UptimeKumaDashboardData) {
    val accent = ServiceType.UPTIME_KUMA.primaryColor
    UptimeKumaCard {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            ServiceIcon(type = ServiceType.UPTIME_KUMA, size = 48.dp, iconSize = 32.dp, cornerRadius = 12.dp)
            Column(modifier = Modifier.weight(1f)) {
                Text(stringResource(R.string.service_uptime_kuma), style = MaterialTheme.typography.titleLarge)
                Text(
                    text = stringResource(R.string.service_uptime_kuma_desc),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        Spacer(modifier = Modifier.height(16.dp))

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            MetricTile(
                label = stringResource(R.string.uptime_kuma_up),
                value = "${data.upCount} / ${data.monitors.size}",
                icon = Icons.Default.CheckCircle,
                tint = accent,
                modifier = Modifier.weight(1f),
            )
            MetricTile(
                label = stringResource(R.string.uptime_kuma_down),
                value = "${data.downCount}",
                icon = Icons.Default.ErrorOutline,
                tint = if (data.downCount > 0) StatusTone.Error.color else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            MetricTile(
                label = stringResource(R.string.uptime_kuma_avg_latency),
                value = data.averageLatencyMs?.let { "${it.roundToInt()} ms" } ?: "—",
                icon = Icons.Default.Speed,
                tint = accent,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun UptimeKumaStatusCard(data: UptimeKumaDashboardData) {
    val counts =
        listOf(
            Triple(StatusTone.Ok, R.string.uptime_kuma_up, data.upCount),
            Triple(StatusTone.Error, R.string.uptime_kuma_down, data.downCount),
            Triple(StatusTone.Warning, R.string.uptime_kuma_pending, data.pendingCount),
            Triple(StatusTone.Info, R.string.uptime_kuma_maintenance, data.maintenanceCount),
            Triple(StatusTone.Warning, R.string.uptime_kuma_cert_expiring, data.expiringCertificates),
            Triple(StatusTone.Unknown, R.string.uptime_kuma_unknown, data.unknownCount),
        )
    val visible = if (data.expiringCertificates > 0 || data.unknownCount > 0) counts else counts.take(4)
    HomelabPanel(title = stringResource(R.string.uptime_kuma_monitors)) {
        if (data.monitors.isNotEmpty()) {
            StatusRail(
                tones = data.monitors.map { statusTone(it.status) },
                description = visible.map { (_, label, value) -> "${stringResource(label)}: $value" }.joinToString(),
            )
        }
        PanelRows(visible) { (tone, label, value) ->
            Row(
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                StatusDot(if (value > 0) tone else StatusTone.Unknown)
                Text(
                    text = stringResource(label),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.weight(1f),
                )
                Text(formatNumber(value), style = MaterialTheme.typography.labelLarge)
            }
        }
    }
}

@Composable
private fun UptimeKumaMonitorCard(monitor: UptimeKumaMonitor) {
    UptimeKumaCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = monitor.name,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    monitor.url?.takeIf { it.isNotBlank() }?.let {
                        Text(
                            text = it,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                StatusMark(statusTone(monitor.status), statusLabel(monitor.status))
            }
            Row(
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier.fillMaxWidth(),
            ) {
                DetailValue(
                    stringResource(R.string.uptime_kuma_response_time),
                    monitor.responseTimeMs?.roundToInt()?.let { "${formatNumber(it)} ms" } ?: "—",
                )
                DetailValue(
                    stringResource(R.string.uptime_kuma_cert_days),
                    monitor.certDaysRemaining?.roundToInt()?.let { "${formatNumber(it)} d" } ?: "—",
                )
                Spacer(modifier = Modifier.weight(1f))
                monitor.type?.takeIf { it.isNotBlank() }?.let { Tag(it) }
            }
        }
    }
}

@Composable
private fun DetailValue(
    label: String,
    value: String,
) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(value, style = MaterialTheme.typography.titleSmall)
    }
}

@Composable
private fun EmptyUptimeKumaCard() {
    StateMessage(icon = Icons.Default.Visibility, title = stringResource(R.string.uptime_kuma_no_monitors))
}

@Composable
private fun UptimeKumaCard(content: @Composable ColumnScope.() -> Unit) {
    PanelCard { Column(modifier = Modifier.padding(16.dp), content = content) }
}

@Composable
private fun statusLabel(status: UptimeKumaMonitorStatus): String =
    when (status) {
        UptimeKumaMonitorStatus.UP -> stringResource(R.string.uptime_kuma_up)
        UptimeKumaMonitorStatus.DOWN -> stringResource(R.string.uptime_kuma_down)
        UptimeKumaMonitorStatus.PENDING -> stringResource(R.string.uptime_kuma_pending)
        UptimeKumaMonitorStatus.MAINTENANCE -> stringResource(R.string.uptime_kuma_maintenance)
        UptimeKumaMonitorStatus.UNKNOWN -> stringResource(R.string.uptime_kuma_unknown)
    }

private fun statusTone(status: UptimeKumaMonitorStatus): StatusTone =
    when (status) {
        UptimeKumaMonitorStatus.UP -> StatusTone.Ok
        UptimeKumaMonitorStatus.DOWN -> StatusTone.Error
        UptimeKumaMonitorStatus.PENDING -> StatusTone.Warning
        UptimeKumaMonitorStatus.MAINTENANCE -> StatusTone.Info
        UptimeKumaMonitorStatus.UNKNOWN -> StatusTone.Unknown
    }

private fun formatNumber(value: Int): String = NumberFormat.getIntegerInstance().format(value)
