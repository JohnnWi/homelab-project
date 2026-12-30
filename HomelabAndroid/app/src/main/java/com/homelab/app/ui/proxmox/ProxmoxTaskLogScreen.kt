package com.homelab.app.ui.proxmox
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxTask
import com.homelab.app.data.remote.dto.proxmox.ProxmoxTaskLogEntry
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxTaskLogScreen(
    node: String,
    upid: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val taskLogState by viewModel.taskLogState.collectAsStateWithLifecycle()
    val taskStatusState by viewModel.taskStatusState.collectAsStateWithLifecycle()
    val listState = rememberLazyListState()

    LaunchedEffect(node, upid) {
        var firstLoad = true
        while (isActive) {
            viewModel.refreshTaskProgress(node, upid, showLoading = firstLoad)
            firstLoad = false

            val task = (viewModel.taskStatusState.value as? UiState.Success)?.data
            if (task != null && !task.isRunning) {
                break
            }
            delay(2_000)
        }
    }

    // Auto-scroll to bottom when log entries change
    LaunchedEffect(taskLogState) {
        if (taskLogState is UiState.Success) {
            val data = (taskLogState as UiState.Success).data
            if (data.isNotEmpty()) {
                listState.animateScrollToItem(data.size - 1)
            }
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(stringResource(R.string.proxmox_task_log_title))
                        val task = (taskStatusState as? UiState.Success)?.data
                        if (task != null) {
                            Text(
                                text =
                                    if (task.isRunning) {
                                        stringResource(R.string.proxmox_running_task)
                                    } else {
                                        (
                                            task.exitstatus
                                                ?: task.status
                                                ?: stringResource(R.string.proxmox_finished_label)
                                        )
                                    },
                                color = if (task.isRunning) StatusGreen else StatusGray,
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = taskLogState) {
                is UiState.Idle, is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchTaskLog(node, upid) },
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchTaskLog(node, upid) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    val logEntries = state.data
                    if (logEntries.isEmpty()) {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                stringResource(R.string.proxmox_empty_log),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    } else {
                        LazyColumn(
                            state = listState,
                            contentPadding = PaddingValues(12.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            val task = (taskStatusState as? UiState.Success)?.data
                            if (task != null) {
                                item(key = "status") {
                                    TaskStatusHeader(task)
                                }
                            }
                            items(logEntries, key = { it.n }) { entry ->
                                LogEntryRow(entry = entry)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TaskStatusHeader(task: ProxmoxTask) {
    Surface(
        color = (if (task.isRunning) StatusTone.Ok else StatusTone.Unknown).containerColor,
        shape = TileShape,
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(bottom = 8.dp),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = if (task.isRunning) stringResource(R.string.proxmox_task_active) else stringResource(R.string.proxmox_task_done),
                color = if (task.isRunning) StatusGreen else StatusGray,
                style = MaterialTheme.typography.labelLarge,
            )
            Text(
                text = task.exitstatus ?: task.status ?: "-",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall,
            )
        }
    }
}

@Composable
private fun LogEntryRow(entry: ProxmoxTaskLogEntry) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = "[${entry.n}]",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.widthIn(min = 40.dp),
            style = MaterialTheme.typography.labelSmall,
        )
        if (!entry.t.isNullOrBlank()) {
            Text(
                text = entry.t,
                fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurface,
                style = MaterialTheme.typography.bodySmall,
            )
        }
    }
}
