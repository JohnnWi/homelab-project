package com.homelab.app.ui.proxmox
import com.homelab.app.R
import androidx.compose.ui.res.stringResource

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.data.remote.dto.proxmox.ProxmoxBackupJob
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxBackupScreen(
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel()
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

    Scaffold(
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
                }
            )
        }
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = { refresh() },
            modifier = Modifier.padding(padding)
        ) {
            Box(modifier = Modifier.fillMaxSize()) {
            when (val state = backupJobsState) {
                is UiState.Idle, is UiState.Loading -> {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchBackupJobs() }
                    )
                }
                is UiState.Success -> {
                    val jobs = state.data
                    if (jobs.isEmpty()) {
                        ProxmoxEmptyState(
                            icon = Icons.Default.Backup,
                            title = stringResource(R.string.proxmox_no_backup_jobs)
                        )
                    } else {
                        LazyColumn(
                            contentPadding = PaddingValues(16.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(jobs, key = { it.id ?: "unknown" }) { job ->
                                BackupJobCard(
                                    job = job,
                                    color = serviceColor,
                                    isDark = isDark,
                                    canRun = job.id != null && viewModel.backupKeys(job).none { it in jobLoadingIds },
                                    onRunNow = { viewModel.triggerBackupJob(job) }
                                )
                            }
                        }
                    }
                }
                else -> {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }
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
    onRunNow: () -> Unit
) {
    val cardColor = color.copy(alpha = if (isDark) 0.07f else 0.08f)

    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = cardColor)
    ) {
        Column(Modifier.padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Backup,
                    contentDescription = null,
                    tint = color,
                    modifier = Modifier.size(22.dp)
                )
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = job.id ?: stringResource(R.string.proxmox_unknown_status),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(if (job.isEnabled) Color.Green else Color.Gray)
                        )
                        Spacer(Modifier.width(4.dp))
                        Text(
                            text = if (job.isEnabled) stringResource(R.string.proxmox_enabled) else stringResource(R.string.proxmox_disabled),
                            fontSize = 11.sp,
                            color = if (job.isEnabled) Color.Green else Color.Gray
                        )
                    }
                }
            }

            Spacer(Modifier.height(10.dp))

            // Schedule
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Schedule, contentDescription = null, tint = Color.Gray, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Text(
                    text = job.schedule ?: stringResource(R.string.proxmox_no_schedule),
                    fontSize = 12.sp,
                    color = Color.Gray
                )
            }

            Spacer(Modifier.height(4.dp))

            // Storage
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Storage, contentDescription = null, tint = Color.Gray, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Text(
                    text = job.storage ?: stringResource(R.string.proxmox_unknown_status),
                    fontSize = 12.sp,
                    color = Color.Gray
                )
            }

            Spacer(Modifier.height(4.dp))

            // Mode and compress
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (!job.mode.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_mode)}: ${job.mode}", fontSize = 10.sp)
                }
                if (!job.compress.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_compress)}: ${job.compress}", fontSize = 10.sp)
                }
                if (job.backupAll) {
                    Chip(text = stringResource(R.string.proxmox_all_vms), fontSize = 10.sp)
                }
            }

            // Target VMs
            if (job.vmidList.isNotEmpty()) {
                Spacer(Modifier.height(4.dp))
                Text(
                    text = "${stringResource(R.string.proxmox_vms_list)}: ${job.vmidList.joinToString(", ")}",
                    fontSize = 11.sp,
                    color = Color.Gray,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Spacer(Modifier.height(8.dp))

            // Run Now button
            Button(
                onClick = onRunNow,
                enabled = canRun,
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = color),
                contentPadding = PaddingValues(vertical = 6.dp)
            ) {
                Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(4.dp))
                Text(stringResource(R.string.proxmox_run_now), fontSize = 12.sp)
            }
        }
    }
}

@Composable
private fun Chip(text: String, fontSize: androidx.compose.ui.unit.TextUnit) {
    Surface(
        modifier = Modifier.clip(RoundedCornerShape(12.dp)),
        color = Color.Gray.copy(alpha = 0.15f)
    ) {
        Text(
            text = text,
            fontSize = fontSize,
            color = Color.Gray,
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
        )
    }
}
