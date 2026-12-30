package com.homelab.app.ui.proxmox

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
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
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.MeterRow
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.loadColor
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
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

private fun proxmoxCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxNodeDetailScreen(
    node: String,
    onNavigateBack: () -> Unit,
    onNavigateToGuest: (String, Int, Boolean) -> Unit,
    onNavigateToUpdates: (String) -> Unit,
    onNavigateToCeph: (String) -> Unit = {},
    onNavigateToServices: (String) -> Unit = {},
    onNavigateToJournal: (String) -> Unit = {},
    onNavigateToNetwork: (String) -> Unit = {},
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val nodeDetailState by viewModel.nodeDetailState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(node) {
        viewModel.fetchNodeDetail(node)
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text("${stringResource(R.string.proxmox_node_label)}: $node") },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { onNavigateToServices(node) }) {
                        Icon(Icons.Default.Settings, contentDescription = stringResource(R.string.proxmox_services))
                    }
                    IconButton(onClick = { onNavigateToJournal(node) }) {
                        Icon(Icons.Default.Description, contentDescription = stringResource(R.string.proxmox_journal))
                    }
                    IconButton(onClick = { viewModel.fetchNodeDetail(node) }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = nodeDetailState) {
                is UiState.Idle -> {
                    // LaunchedEffect will trigger fetch
                    LoadingScreen()
                }
                is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchNodeDetail(node) },
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchNodeDetail(node) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    val data = state.data
                    PullToRefreshBox(
                        isRefreshing = isRefreshing,
                        onRefresh = {
                            isRefreshing = true
                            scope.launch {
                                viewModel.fetchNodeDetail(node)
                                isRefreshing = false
                            }
                        },
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        LazyColumn(
                            modifier = Modifier.animateContentSize(),
                            contentPadding = PaddingValues(16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            // Status Card
                            item {
                                PanelCard {
                                    Column(Modifier.padding(16.dp)) {
                                        Row(
                                            Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text(
                                                stringResource(R.string.proxmox_status),
                                                style = MaterialTheme.typography.titleMedium,
                                            )
                                            Text(
                                                data.status.pveversion ?: "-",
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                style = MaterialTheme.typography.bodySmall,
                                            )
                                        }
                                        Spacer(Modifier.height(12.dp))

                                        // Uptime
                                        InfoRow(label = stringResource(R.string.proxmox_uptime), value = data.status.formattedUptime)
                                        HorizontalDivider(Modifier.padding(vertical = 8.dp), color = StatusGray.copy(alpha = 0.15f))

                                        // Kernel
                                        if (!data.status.kversion.isNullOrBlank()) {
                                            InfoRow(label = stringResource(R.string.proxmox_kernel), value = data.status.kversion)
                                            HorizontalDivider(Modifier.padding(vertical = 8.dp), color = StatusGray.copy(alpha = 0.15f))
                                        }

                                        // CPUs
                                        if (data.status.cpus != null) {
                                            InfoRow(label = stringResource(R.string.proxmox_cpus), value = "${data.status.cpus}")
                                            HorizontalDivider(Modifier.padding(vertical = 8.dp), color = StatusGray.copy(alpha = 0.15f))
                                        }

                                        // Progress bars
                                        MeterRow(stringResource(R.string.proxmox_cpu), data.status.cpuPercent, accent = serviceColor)
                                        Spacer(Modifier.height(8.dp))
                                        MeterRow(
                                            stringResource(R.string.proxmox_ram),
                                            data.status.memPercent,
                                            detail =
                                                formatBytes(data.status.mem ?: 0L) + " / " + formatBytes(data.status.maxmem ?: 0L),
                                            accent = serviceColor,
                                        )
                                        Spacer(Modifier.height(8.dp))
                                        if ((data.status.maxswap ?: 0) > 0) {
                                            MeterRow(
                                                stringResource(R.string.proxmox_swap),
                                                data.status.swapPercent,
                                                detail =
                                                    formatBytes(data.status.swap ?: 0L) + " / " + formatBytes(data.status.maxswap ?: 0L),
                                                accent = serviceColor,
                                            )
                                            Spacer(Modifier.height(8.dp))
                                        }
                                        data.status.rootfs?.let { rootfs ->
                                            MeterRow(
                                                stringResource(R.string.proxmox_rootfs),
                                                data.status.rootfsPercent,
                                                detail =
                                                    formatBytes(rootfs.used ?: 0L) + " / " + formatBytes(rootfs.total ?: 0L),
                                                accent = serviceColor,
                                                capacity = true,
                                            )
                                        }

                                        Spacer(Modifier.height(12.dp))

                                        // Updates, Ceph and Network buttons
                                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                            ActionTile(Icons.Default.Download, stringResource(R.string.proxmox_updates_label), {
                                                onNavigateToUpdates(node)
                                            }, Modifier.weight(1f), tint = serviceColor)
                                            ActionTile(Icons.Default.Storage, stringResource(R.string.proxmox_ceph), {
                                                onNavigateToCeph(node)
                                            }, Modifier.weight(1f), tint = serviceColor)
                                            ActionTile(Icons.Default.Lan, stringResource(R.string.proxmox_network_config), {
                                                onNavigateToNetwork(node)
                                            }, Modifier.weight(1f), tint = serviceColor)
                                        }
                                    }
                                }
                            }

                            // VMs Section
                            if (data.vms.isNotEmpty()) {
                                item {
                                    SectionHeader("${stringResource(R.string.proxmox_vms)} (${data.vms.size})")
                                }
                                items(data.vms, key = { it.vmid }) { vm ->
                                    GuestRowCard(vm = vm, lxc = null, node = node, isQemu = true, color = serviceColor, isDark = isDark, onNavigate = {
                                        onNavigateToGuest(node, vm.vmid, true)
                                    })
                                }
                            }

                            // LXCs Section
                            if (data.lxcs.isNotEmpty()) {
                                item {
                                    SectionHeader("${stringResource(R.string.proxmox_containers)} (${data.lxcs.size})")
                                }
                                items(data.lxcs, key = { it.vmid }) { lxc ->
                                    GuestRowCard(vm = null, lxc = lxc, node = node, isQemu = false, color = serviceColor, isDark = isDark, onNavigate = {
                                        onNavigateToGuest(node, lxc.vmid, false)
                                    })
                                }
                            }

                            // Tasks Section
                            item {
                                SectionHeader("${stringResource(R.string.proxmox_recent_tasks_label)} (${data.tasks.size})")
                            }
                            if (data.tasks.isEmpty()) {
                                item {
                                    PanelCard {
                                        Text(
                                            stringResource(R.string.proxmox_empty_tasks),
                                            Modifier.padding(16.dp),
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    }
                                }
                            } else {
                                items(data.tasks, key = { it.upid }) { task ->
                                    TaskRow(task = task, isDark = isDark)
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
private fun InfoRow(
    label: String,
    value: String,
) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
        Text(value, style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
private fun GuestRowCard(
    vm: ProxmoxVM?,
    lxc: ProxmoxLXC? = null,
    node: String,
    isQemu: Boolean,
    color: Color,
    isDark: Boolean,
    onNavigate: () -> Unit,
) {
    val name = vm?.displayName ?: lxc?.displayName ?: stringResource(R.string.proxmox_unknown_status)
    val isRunning = vm?.isRunning ?: (lxc?.isRunning ?: false)
    val cpuPercent = vm?.cpuPercent ?: (lxc?.cpuPercent ?: 0.0)
    val memPercent = vm?.memPercent ?: (lxc?.memPercent ?: 0.0)
    val vmid = vm?.vmid ?: (lxc?.vmid ?: 0)

    PanelCard(
        onClick = { onNavigate() },
    ) {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                if (isQemu) Icons.Default.Computer else Icons.Default.Storage,
                contentDescription = null,
                tint = if (isRunning) color else StatusGray,
                modifier = Modifier.size(20.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    name,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.labelMedium,
                )
                Text(
                    "#$vmid",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            Column(horizontalAlignment = Alignment.End) {
                StatusDot(
                    tone =
                        if (isRunning) {
                            StatusTone.Ok
                        } else if (vm?.isStopped
                            ?: (lxc?.isStopped ?: false)
                        ) {
                            StatusTone.Unknown
                        } else {
                            StatusTone.Warning
                        },
                    label = stringResource(if (isRunning) R.string.proxmox_running else R.string.proxmox_stopped),
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    "${stringResource(R.string.proxmox_cpu)}: ${String.format("%.0f", cpuPercent)}%",
                    color = loadColor((cpuPercent / 100).toFloat(), MaterialTheme.colorScheme.onSurface),
                    style = MaterialTheme.typography.bodySmall,
                )
                Text(
                    "${stringResource(R.string.proxmox_ram)}: ${String.format("%.0f", memPercent)}%",
                    color = loadColor((memPercent / 100).toFloat(), MaterialTheme.colorScheme.onSurface),
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}

@Composable
private fun TaskRow(
    task: ProxmoxTask,
    isDark: Boolean,
) {
    PanelCard {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                if (task.isOk) {
                    Icons.Default.CheckCircle
                } else if (task.isRunning) {
                    Icons.Default.Sync
                } else {
                    Icons.Default.Warning
                },
                contentDescription = null,
                tint =
                    if (task.isOk) {
                        StatusGreen
                    } else if (task.isRunning) {
                        StatusBlue
                    } else {
                        StatusRed
                    },
                modifier = Modifier.size(18.dp),
            )
            Spacer(Modifier.width(8.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    task.type ?: stringResource(R.string.proxmox_unknown_lower),
                    style = MaterialTheme.typography.labelMedium,
                )
                Text(
                    task.user ?: "-",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(
                    task.formattedStart,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
                Text(
                    task.duration,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}

private fun formatBytes(bytes: Long): String {
    val b = bytes.toDouble()
    return when {
        b >= 1_099_511_627_776 -> String.format("%.1f TB", b / 1_099_511_627_776)
        b >= 1_073_741_824 -> String.format("%.1f GB", b / 1_073_741_824)
        b >= 1_048_576 -> String.format("%.1f MB", b / 1_048_576)
        b >= 1024 -> String.format("%.1f KB", b / 1024)
        else -> "$bytes B"
    }
}
