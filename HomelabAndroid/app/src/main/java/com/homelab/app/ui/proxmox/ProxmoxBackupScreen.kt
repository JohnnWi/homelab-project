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
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxBackupJob
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxBackupScreen(
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val jobLoadingIds by viewModel.jobLoadingIds.collectAsStateWithLifecycle()
    val backupJobsState by viewModel.backupJobsState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        viewModel.fetchBackupJobs()
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchBackupJobs()
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_backup_jobs)) },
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
                when (val state = backupJobsState) {
                    is UiState.Idle, is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = state.retryAction ?: { viewModel.fetchBackupJobs() },
                        )
                    }
                    is UiState.Success -> {
                        val jobs = state.data
                        if (jobs.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.Backup,
                                title = stringResource(R.string.proxmox_no_backup_jobs),
                            )
                        } else {
                            LazyColumn(
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                items(jobs, key = { it.id ?: "unknown" }) { job ->
                                    BackupJobCard(
                                        job = job,
                                        color = serviceColor,
                                        isDark = isDark,
                                        canRun = job.id != null && viewModel.backupKeys(job).none { it in jobLoadingIds },
                                        onRunNow = { viewModel.triggerBackupJob(job) },
                                    )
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
}

@Composable
private fun BackupJobCard(
    job: ProxmoxBackupJob,
    color: Color,
    isDark: Boolean,
    canRun: Boolean,
    onRunNow: () -> Unit,
) {
    PanelCard {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Backup,
                    contentDescription = null,
                    tint = color,
                    modifier = Modifier.size(22.dp),
                )
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = job.id ?: stringResource(R.string.proxmox_unknown_status),
                        style = MaterialTheme.typography.labelLarge,
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        StatusDot(if (job.isEnabled) StatusTone.Ok else StatusTone.Unknown)
                        Spacer(Modifier.width(4.dp))
                        Text(
                            text =
                                if (job.isEnabled) {
                                    stringResource(
                                        R.string.proxmox_enabled,
                                    )
                                } else {
                                    stringResource(R.string.proxmox_disabled)
                                },
                            color = if (job.isEnabled) StatusGreen else StatusGray,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }

            Spacer(Modifier.height(10.dp))

            // Schedule
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Schedule,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(14.dp),
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = job.schedule ?: stringResource(R.string.proxmox_no_schedule),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }

            Spacer(Modifier.height(4.dp))

            // Storage
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Storage,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(14.dp),
                )
                Spacer(Modifier.width(6.dp))
                Text(
                    text = job.storage ?: stringResource(R.string.proxmox_unknown_status),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }

            Spacer(Modifier.height(4.dp))

            // Mode and compress
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (!job.mode.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_mode)}: ${job.mode}", fontSize = 11.sp)
                }
                if (!job.compress.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_compress)}: ${job.compress}", fontSize = 11.sp)
                }
                if (job.backupAll) {
                    Chip(text = stringResource(R.string.proxmox_all_vms), fontSize = 11.sp)
                }
            }

            // Target VMs
            if (job.vmidList.isNotEmpty()) {
                Spacer(Modifier.height(4.dp))
                Text(
                    text = "${stringResource(R.string.proxmox_vms_list)}: ${job.vmidList.joinToString(", ")}",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                )
            }

            Spacer(Modifier.height(8.dp))

            // Run Now button
            OutlinedButton(
                onClick = onRunNow,
                enabled = canRun,
                modifier = Modifier.fillMaxWidth(),
                shape = FieldShape,
            ) {
                Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(4.dp))
                Text(stringResource(R.string.proxmox_run_now), style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

@Composable
private fun Chip(
    text: String,
    fontSize: androidx.compose.ui.unit.TextUnit,
) {
    Tag(text)
}
