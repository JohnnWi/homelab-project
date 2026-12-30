package com.homelab.app.ui.proxmox

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import com.homelab.app.data.remote.dto.proxmox.ProxmoxTask
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxGlobalTasksScreen(
    onNavigateBack: () -> Unit,
    onNavigateToTaskLog: (String, String) -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val globalTasksState by viewModel.globalTasksState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isGlobalTasksRefreshing.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_cluster_tasks)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchGlobalTasks() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = globalTasksState) {
                is UiState.Idle -> {
                    LaunchedEffect(Unit) {
                        viewModel.fetchGlobalTasks()
                    }
                    LoadingScreen()
                }
                is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchGlobalTasks() },
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchGlobalTasks() },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    val tasks = state.data
                    PullToRefreshBox(
                        isRefreshing = isRefreshing,
                        onRefresh = { viewModel.refreshGlobalTasks() },
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        if (tasks.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.CheckCircle,
                                title = stringResource(R.string.proxmox_no_tasks_found),
                                subtitle = stringResource(R.string.proxmox_tasks_found),
                            )
                        } else {
                            LazyColumn(
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                items(tasks, key = { it.upid }) { task ->
                                    GlobalTaskRow(
                                        task = task,
                                        isDark = isDark,
                                        serviceColor = serviceColor,
                                        onClick = {
                                            onNavigateToTaskLog(task.node ?: "", task.upid)
                                        },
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

@Composable
private fun GlobalTaskRow(
    task: ProxmoxTask,
    isDark: Boolean,
    serviceColor: Color,
    onClick: () -> Unit,
) {
    val statusColor =
        if (task.isOk) {
            StatusGreen
        } else if (task.isRunning) {
            StatusBlue
        } else {
            StatusRed
        }

    PanelCard(
        onClick = { onClick() },
    ) {
        Row(
            modifier = Modifier.padding(12.dp).fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Status icon
            Icon(
                if (task.isOk) {
                    Icons.Default.CheckCircle
                } else if (task.isRunning) {
                    Icons.Default.Sync
                } else {
                    Icons.Default.Warning
                },
                contentDescription = null,
                tint = statusColor,
                modifier = Modifier.size(20.dp),
            )
            Spacer(Modifier.width(8.dp))

            Column(modifier = Modifier.weight(1f)) {
                // Node badge + Task type
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (!task.node.isNullOrBlank()) {
                        Tag(task.node, color = serviceColor)
                        Spacer(Modifier.width(6.dp))
                    }
                    Text(
                        text = task.type ?: stringResource(R.string.proxmox_unknown_lower),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
                Spacer(Modifier.height(4.dp))

                // User
                Text(
                    text = task.user ?: "-",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }

            // Right column: duration + time
            Column(
                horizontalAlignment = Alignment.End,
            ) {
                Text(
                    text = task.duration,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.labelSmall,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = task.formattedStart,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}
