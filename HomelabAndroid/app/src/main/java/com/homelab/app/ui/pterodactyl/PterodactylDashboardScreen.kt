package com.homelab.app.ui.pterodactyl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.pterodactyl.PterodactylResources
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun PterodactylDashboardScreen(
    viewModel: PterodactylViewModel = hiltViewModel(),
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val actionServerId by viewModel.actionServerId.collectAsStateWithLifecycle()

    val currentInstance = instances.find { it.id == viewModel.instanceId }
    val title = currentInstance?.label?.takeIf { it.isNotBlank() } ?: ServiceType.PTERODACTYL.displayName

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(viewModel) {
        viewModel.messages.collect { snackbarHostState.showSnackbar(it) }
    }

    ServicePage(
        ServiceType.PTERODACTYL,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = title,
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
                    IconButton(onClick = { viewModel.refresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { paddingValues ->
        Column(modifier = Modifier.fillMaxSize().padding(paddingValues)) {
            if (instances.size > 1) {
                ServiceInstancePicker(
                    instances = instances,
                    selectedInstanceId = viewModel.instanceId,
                    onInstanceSelected = { onNavigateToInstance(it.id) },
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                )
            }

            when (val s = state) {
                is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = s.message,
                        onRetry = s.retryAction ?: { viewModel.refresh() },
                    )
                }
                is UiState.Success -> {
                    val servers = s.data
                    if (servers.isEmpty()) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = stringResource(R.string.pterodactyl_no_servers),
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    } else {
                        PullToRefreshBox(isRefreshing = isRefreshing, onRefresh = { viewModel.refresh() }) {
                            LazyColumn(
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(servers, key = { it.server.identifier }) { item ->
                                    PterodactylServerCard(
                                        item = item,
                                        isActionPending = actionServerId == item.server.identifier,
                                        onPowerSignal = { signal ->
                                            viewModel.sendPowerSignal(item.server.identifier, signal)
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
                else -> {}
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PterodactylServerCard(
    item: PterodactylServerWithResources,
    isActionPending: Boolean,
    onPowerSignal: (String) -> Unit,
) {
    val server = item.server
    val res = item.resources
    val state = res?.currentState ?: server.status ?: "offline"
    val isRunning = state == "running"
    val isStarting = state == "starting"
    val isStopping = state == "stopping"

    val tone =
        when {
            server.isSuspended -> StatusTone.Error
            server.isInstalling -> StatusTone.Info
            isRunning -> StatusTone.Ok
            isStarting || isStopping -> StatusTone.Info
            else -> StatusTone.Unknown
        }
    val statusLabel =
        when {
            server.isSuspended -> stringResource(R.string.pterodactyl_status_suspended)
            server.isInstalling -> stringResource(R.string.pterodactyl_status_installing)
            isRunning -> stringResource(R.string.pterodactyl_status_running)
            isStarting -> stringResource(R.string.pterodactyl_status_starting)
            isStopping -> stringResource(R.string.pterodactyl_status_stopping)
            else -> stringResource(R.string.pterodactyl_status_offline)
        }

    PanelCard {
        Column(modifier = Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = server.name,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (tone == StatusTone.Ok || tone == StatusTone.Unknown) {
                    StatusMark(tone, statusLabel)
                } else {
                    StatusBadge(tone, statusLabel)
                }
                if (isActionPending) {
                    Spacer(modifier = Modifier.width(8.dp))
                    CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                }
            }

            if (res != null && !server.isSuspended) {
                Spacer(modifier = Modifier.height(12.dp))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    ResourceChip(
                        icon = Icons.Default.Speed,
                        label = stringResource(R.string.pterodactyl_cpu),
                        value = ResourceFormatters.formatPercent(res.resources.cpuAbsolute),
                    )
                    ResourceChip(
                        icon = Icons.Default.Memory,
                        label = stringResource(R.string.pterodactyl_ram),
                        value = ResourceFormatters.formatBytes(res.resources.memoryBytes.toDouble(), LocalContext.current),
                    )
                    ResourceChip(
                        icon = Icons.Default.Storage,
                        label = stringResource(R.string.pterodactyl_disk),
                        value = ResourceFormatters.formatBytes(res.resources.diskBytes.toDouble(), LocalContext.current),
                    )
                    val uptimeSecs = res.resources.uptime / 1000L
                    if (uptimeSecs > 0) {
                        ResourceChip(
                            icon = Icons.Default.Timer,
                            label = stringResource(R.string.pterodactyl_uptime),
                            value = formatUptime(uptimeSecs),
                        )
                    }
                }
            }

            if (!server.isSuspended && !isActionPending) {
                Spacer(modifier = Modifier.height(12.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (!isRunning && !isStarting) {
                        ActionTile(
                            icon = Icons.Default.PlayArrow,
                            label = stringResource(R.string.pterodactyl_action_start),
                            onClick = { onPowerSignal("start") },
                            modifier = Modifier.weight(1f),
                        )
                    }
                    if (isRunning || isStarting) {
                        ActionTile(
                            icon = Icons.Default.Refresh,
                            label = stringResource(R.string.pterodactyl_action_restart),
                            onClick = { onPowerSignal("restart") },
                            modifier = Modifier.weight(1f),
                        )
                        ActionTile(
                            icon = Icons.Default.Stop,
                            label = stringResource(R.string.pterodactyl_action_stop),
                            onClick = { onPowerSignal("stop") },
                            modifier = Modifier.weight(1f),
                        )
                    }
                    if (isRunning) {
                        ActionTile(
                            icon = Icons.Default.Warning,
                            label = stringResource(R.string.pterodactyl_action_kill),
                            onClick = { onPowerSignal("kill") },
                            tint = MaterialTheme.colorScheme.error,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ResourceChip(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
) {
    AssistChip(
        onClick = {},
        label = { Text("$label: $value", style = MaterialTheme.typography.labelSmall) },
        leadingIcon = { Icon(icon, contentDescription = null, modifier = Modifier.size(14.dp)) },
        colors =
            AssistChipDefaults.assistChipColors(
                containerColor = MaterialTheme.colorScheme.surfaceVariant,
            ),
    )
}

private fun formatUptime(seconds: Long): String {
    val days = seconds / 86400
    val hours = (seconds % 86400) / 3600
    val mins = (seconds % 3600) / 60
    return when {
        days > 0 -> "${days}d ${hours}h"
        hours > 0 -> "${hours}h ${mins}m"
        else -> "${mins}m"
    }
}
