package com.homelab.app.ui.proxmox
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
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
import com.homelab.app.data.remote.dto.proxmox.*
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.MeterRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.StatusBlue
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
import kotlinx.coroutines.launch

private fun cephCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxCephScreen(
    node: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val cephState by viewModel.cephStatusState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(node) {
        viewModel.fetchCephStatus(node)
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchCephStatus(node)
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text("Ceph - $node") },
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
            modifier = Modifier.padding(padding),
        ) {
            Box(modifier = Modifier.fillMaxSize()) {
                when (val state = cephState) {
                    is UiState.Idle -> {
                        LoadingScreen()
                    }
                    is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = { viewModel.fetchCephStatus(node) },
                        )
                    }
                    is UiState.Offline -> {
                        ErrorScreen(
                            message = stringResource(R.string.error_network),
                            onRetry = { viewModel.fetchCephStatus(node) },
                            isOffline = true,
                        )
                    }
                    is UiState.Success -> {
                        val ceph = state.data
                        val hasCephData =
                            ceph.health != null ||
                                !(ceph.monmap?.mons.isNullOrEmpty()) ||
                                ceph.osdmap != null ||
                                ceph.pgmap != null

                        if (!hasCephData) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.Storage,
                                title = stringResource(R.string.proxmox_no_ceph),
                            )
                        } else {
                            LazyColumn(
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                // Health Card
                                item {
                                    val healthStatus = ceph.health?.status ?: stringResource(R.string.proxmox_unknown_status)
                                    val healthColor =
                                        when (healthStatus.lowercase()) {
                                            "ok", "health_ok", "health_warn" ->
                                                if (healthStatus.lowercase().contains(
                                                        "warn",
                                                    )
                                                ) {
                                                    StatusOrange
                                                } else {
                                                    StatusGreen
                                                }
                                            "err", "health_err" -> StatusRed
                                            else -> StatusGray
                                        }
                                    PanelCard {
                                        Column(Modifier.padding(16.dp)) {
                                            Row(
                                                Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Row(verticalAlignment = Alignment.CenterVertically) {
                                                    Icon(
                                                        Icons.Default.HealthAndSafety,
                                                        contentDescription = null,
                                                        tint = healthColor,
                                                        modifier = Modifier.size(24.dp),
                                                    )
                                                    Spacer(Modifier.width(10.dp))
                                                    Text(
                                                        stringResource(R.string.proxmox_health),
                                                        style = MaterialTheme.typography.titleMedium,
                                                    )
                                                }
                                                Row(verticalAlignment = Alignment.CenterVertically) {
                                                    Box(Modifier.size(8.dp).background(healthColor, CircleShape))
                                                    Spacer(Modifier.width(6.dp))
                                                    Text(
                                                        healthStatus,
                                                        color = healthColor,
                                                        style = MaterialTheme.typography.labelLarge,
                                                    )
                                                }
                                            }
                                            // Show warnings if any
                                            ceph.health?.checks?.let { checks ->
                                                if (checks.isNotEmpty()) {
                                                    Spacer(Modifier.height(8.dp))
                                                    checks.entries
                                                        .filter { it.value.severity == "HEALTH_WARN" || it.value.severity == "HEALTH_ERR" }
                                                        .take(
                                                            3,
                                                        ).forEach { (key, check) ->
                                                            Text(
                                                                text = check.summary?.message ?: key,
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
                                }

                                // Monitors Card
                                ceph.monmap?.mons?.let { mons ->
                                    if (mons.isNotEmpty()) {
                                        item {
                                            PanelCard {
                                                Column(Modifier.padding(16.dp)) {
                                                    Text(
                                                        stringResource(R.string.proxmox_monitors, mons.size),
                                                        style = MaterialTheme.typography.titleSmall,
                                                    )
                                                    Spacer(Modifier.height(8.dp))
                                                    mons.forEach { mon ->
                                                        Row(
                                                            Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                                            horizontalArrangement = Arrangement.SpaceBetween,
                                                            verticalAlignment = Alignment.CenterVertically,
                                                        ) {
                                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                                Icon(
                                                                    Icons.Default.Storage,
                                                                    contentDescription = null,
                                                                    tint = serviceColor,
                                                                    modifier = Modifier.size(18.dp),
                                                                )
                                                                Spacer(Modifier.width(8.dp))
                                                                Text(
                                                                    mon.name,
                                                                    style = MaterialTheme.typography.labelMedium,
                                                                )
                                                            }
                                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                                Text(
                                                                    stringResource(R.string.proxmox_rank_label, mon.rank.toString()),
                                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                                    style = MaterialTheme.typography.bodySmall,
                                                                )
                                                                Spacer(Modifier.width(8.dp))
                                                                Text(
                                                                    mon.state ?: "unknown",
                                                                    color = if (mon.state == "leader") StatusGreen else StatusGray,
                                                                    style = MaterialTheme.typography.labelSmall,
                                                                )
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // OSD Map Card
                                ceph.osdmap?.let { osdmap ->
                                    item {
                                        PanelCard {
                                            Column(Modifier.padding(16.dp)) {
                                                Text(
                                                    stringResource(R.string.proxmox_osd_map),
                                                    style = MaterialTheme.typography.titleSmall,
                                                )
                                                Spacer(Modifier.height(8.dp))
                                                MetricGrid(
                                                    listOf(
                                                        "Total" to "${osdmap.num_osds ?: 0}",
                                                        "Up" to "${osdmap.num_up_osds ?: 0}",
                                                        "In" to "${osdmap.num_in_osds ?: 0}",
                                                    ),
                                                )
                                            }
                                        }
                                    }
                                }

                                // OSD List
                                ceph.osdmap?.osds?.let { osds ->
                                    if (osds.isNotEmpty()) {
                                        item {
                                            SectionHeader(stringResource(R.string.proxmox_osds, osds.size))
                                        }
                                        items(osds, key = { it.osd }) { osd ->
                                            PanelCard {
                                                Row(
                                                    Modifier.padding(12.dp).fillMaxWidth(),
                                                    horizontalArrangement = Arrangement.SpaceBetween,
                                                    verticalAlignment = Alignment.CenterVertically,
                                                ) {
                                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                                        StatusDot(
                                                            if (osd.isUp &&
                                                                osd.isIn
                                                            ) {
                                                                StatusTone.Ok
                                                            } else if (osd.isUp) {
                                                                StatusTone.Warning
                                                            } else {
                                                                StatusTone.Error
                                                            },
                                                        )
                                                        Spacer(Modifier.width(8.dp))
                                                        Text(
                                                            "OSD ${osd.osd}",
                                                            style = MaterialTheme.typography.labelMedium,
                                                        )
                                                    }
                                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                                        Text(
                                                            osd.displayWeight,
                                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                            style = MaterialTheme.typography.bodySmall,
                                                        )
                                                        Spacer(Modifier.width(8.dp))
                                                        Text(
                                                            if (osd.isUp) {
                                                                stringResource(
                                                                    R.string.proxmox_up,
                                                                )
                                                            } else {
                                                                stringResource(R.string.proxmox_down)
                                                            },
                                                            color = if (osd.isUp) StatusGreen else StatusRed,
                                                            style = MaterialTheme.typography.labelSmall,
                                                        )
                                                        Spacer(Modifier.width(4.dp))
                                                        Text(
                                                            if (osd.isIn) {
                                                                stringResource(
                                                                    R.string.proxmox_in_status,
                                                                )
                                                            } else {
                                                                stringResource(R.string.proxmox_out_status)
                                                            },
                                                            color = if (osd.isIn) StatusBlue else StatusGray,
                                                            style = MaterialTheme.typography.labelSmall,
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // PG Map Card
                                ceph.pgmap?.let { pgmap ->
                                    item {
                                        PanelCard {
                                            Column(Modifier.padding(16.dp)) {
                                                Text(
                                                    stringResource(R.string.proxmox_placement_groups),
                                                    style = MaterialTheme.typography.titleSmall,
                                                )
                                                Spacer(Modifier.height(8.dp))
                                                pgmap.num_pgs?.let { numPgs ->
                                                    Text(
                                                        "${stringResource(R.string.proxmox_total_pgs)}: $numPgs",
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        style = MaterialTheme.typography.bodySmall,
                                                    )
                                                }
                                                Spacer(Modifier.height(8.dp))
                                                // PG States
                                                pgmap.pgs_by_state?.take(5)?.forEach { pgState ->
                                                    Row(
                                                        Modifier.fillMaxWidth().padding(vertical = 2.dp),
                                                        horizontalArrangement = Arrangement.SpaceBetween,
                                                    ) {
                                                        Text(
                                                            pgState.state_name,
                                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                            style = MaterialTheme.typography.bodySmall,
                                                        )
                                                        Text(
                                                            pgState.count.toString(),
                                                            style = MaterialTheme.typography.labelSmall,
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Data Usage Card
                                    item {
                                        PanelCard {
                                            Column(Modifier.padding(16.dp)) {
                                                Text(
                                                    stringResource(R.string.proxmox_data_usage),
                                                    style = MaterialTheme.typography.titleSmall,
                                                )
                                                Spacer(Modifier.height(8.dp))
                                                // Progress bar
                                                MeterRow(
                                                    stringResource(R.string.proxmox_used),
                                                    pgmap.usagePercent,
                                                    accent = serviceColor,
                                                    capacity = true,
                                                    decimals = 1,
                                                )
                                                Spacer(Modifier.height(8.dp))
                                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                                    Text(
                                                        "${stringResource(R.string.proxmox_used)}: ${formatBytes(pgmap.bytes_used ?: 0L)}",
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        style = MaterialTheme.typography.bodySmall,
                                                    )
                                                    Text(
                                                        "${stringResource(
                                                            R.string.proxmox_total,
                                                        )}: ${formatBytes(pgmap.bytes_total ?: 0L)}",
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        style = MaterialTheme.typography.bodySmall,
                                                    )
                                                }
                                                Spacer(Modifier.height(4.dp))
                                                Text(
                                                    "${stringResource(
                                                        R.string.proxmox_available,
                                                    )}: ${formatBytes(pgmap.bytes_avail ?: 0L)}",
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    style = MaterialTheme.typography.bodySmall,
                                                )
                                            }
                                        }
                                    }
                                }

                                // FS Map (if present)
                                ceph.fsmap?.let { fsmap ->
                                    item {
                                        PanelCard {
                                            Column(Modifier.padding(16.dp)) {
                                                Text(
                                                    stringResource(R.string.proxmox_fs_map),
                                                    style = MaterialTheme.typography.titleSmall,
                                                )
                                                Spacer(Modifier.height(8.dp))
                                                fsmap.epoch?.let { epoch ->
                                                    Text(
                                                        "${stringResource(R.string.proxmox_epoch)}: $epoch",
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        style = MaterialTheme.typography.bodySmall,
                                                    )
                                                }
                                                fsmap.by_rank?.let { ranks ->
                                                    ranks.forEach { rank ->
                                                        Row(
                                                            Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                                            horizontalArrangement = Arrangement.SpaceBetween,
                                                        ) {
                                                            Text(
                                                                rank.name ?: stringResource(R.string.proxmox_unknown_status),
                                                                style = MaterialTheme.typography.bodySmall,
                                                            )
                                                            Text(
                                                                rank.state ?: "-",
                                                                color = if (rank.state == "up:active") StatusGreen else StatusGray,
                                                                style = MaterialTheme.typography.bodySmall,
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
                }
            }
        }
    }
}

private fun formatBytes(bytes: Long): String =
    when {
        bytes >= 1_099_511_627_776 -> String.format("%.1f TB", bytes.toDouble() / 1_099_511_627_776)
        bytes >= 1_073_741_824 -> String.format("%.1f GB", bytes.toDouble() / 1_073_741_824)
        bytes >= 1_048_576 -> String.format("%.1f MB", bytes.toDouble() / 1_048_576)
        bytes >= 1024 -> String.format("%.1f KB", bytes.toDouble() / 1024)
        else -> "$bytes B"
    }
