package com.homelab.app.ui.unraid

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.unraidBytes
import com.homelab.app.data.repository.UnraidDashboardSnapshot
import com.homelab.app.data.repository.UnraidDisk
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UnraidDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: UnraidViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.UNRAID.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_unraid),
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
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
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background)
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(unraidBrush(accent))
                .padding(paddingValues)
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
                is UiState.Error -> ErrorScreen(
                    message = state.message,
                    onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) }
                )
                UiState.Offline -> ErrorScreen(
                    message = stringResource(R.string.error_network),
                    onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                    isOffline = true
                )
                is UiState.Success -> UnraidContent(
                    data = state.data,
                    instances = instances,
                    selectedInstanceId = viewModel.instanceId,
                    onInstanceSelected = {
                        viewModel.setPreferredInstance(it.id)
                        onNavigateToInstance(it.id)
                    }
                )
            }
        }
    }
}

@Composable
private fun UnraidContent(
    data: UnraidDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit
) {
    val context = LocalContext.current
    val unavailable = stringResource(R.string.unraid_unavailable)
    val errors = stringResource(R.string.unraid_errors)
    fun bytes(value: Double?) = value?.let { ResourceFormatters.formatBytes(it, context) } ?: "—"
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.unraid_instance_label)
            )
        }

        val capacity = data.array?.capacity?.kilobytes
        item {
            UnraidCard(title = stringResource(R.string.unraid_array), icon = Icons.Default.Storage) {
                Text(data.array?.state ?: unavailable, color = ServiceType.UNRAID.primaryColor)
                Text("${bytes(capacity?.used.unraidBytes())} / ${bytes(capacity?.total.unraidBytes())}")
            }
        }

        fun androidx.compose.foundation.lazy.LazyListScope.panel(title: Int, rows: List<String>?) {
            item {
                UnraidCard(title = stringResource(title)) {
                    if (rows == null) Text(unavailable)
                    else if (rows.isEmpty()) Text(stringResource(R.string.unraid_empty))
                    else rows.forEachIndexed { index, text ->
                        if (index > 0) Spacer(Modifier.height(12.dp))
                        Text(text, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }

        fun disks(rows: List<UnraidDisk>?) = rows?.map { disk ->
            val size = bytes(disk.size?.content.unraidBytes())
            val temperature = disk.temp?.let { "$it °C" } ?: "—"
            val identity = listOfNotNull(disk.name, disk.device).joinToString(" · ")
            "${identity.ifBlank { disk.type }} · ${disk.status ?: "—"}\n$size · $temperature · $errors: ${disk.numErrors?.content ?: "—"}"
        }
        panel(R.string.unraid_parity, disks(data.array?.parities))
        panel(R.string.unraid_data, disks(data.array?.disks))
        panel(R.string.unraid_cache, disks(data.array?.caches))
        panel(R.string.unraid_docker, data.containers?.map { "${it.displayName ?: it.image}\n${it.state} · ${it.status}" })
        panel(R.string.truenas_virtual_machines, data.domains?.map { "${it.name ?: "—"} · ${it.state}" })
        item {
            UnraidCard(title = stringResource(R.string.truenas_system), icon = Icons.Default.Dns) {
                val info = data.info
                if (info == null) {
                    Text(unavailable)
                } else {
                    val os = info.os
                    Text(os?.hostname ?: "—", fontWeight = FontWeight.Bold)
                    Text(listOfNotNull(os?.platform, os?.distro, os?.release).joinToString(" ").ifBlank { "—" })
                    Text(listOfNotNull(info.cpu?.brand, info.cpu?.cores?.let { stringResource(R.string.unraid_cores, it) }).joinToString(" · ").ifBlank { "—" })
                    val ram = info.memory?.layout?.takeIf { it.isNotEmpty() }?.sumOf { it.size.content.toDoubleOrNull() ?: Double.NaN }
                    Text(stringResource(R.string.truenas_memory) + " · " + bytes(ram?.takeIf { it.isFinite() }))
                }
            }
        }
    }
}

@Composable
private fun UnraidCard(
    modifier: Modifier = Modifier,
    title: String? = null,
    icon: ImageVector? = null,
    content: @Composable () -> Unit
) {
    Surface(
        shape = RoundedCornerShape(18.dp),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        tonalElevation = 1.dp,
        modifier = modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            if (title != null) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 14.dp)) {
                    if (icon != null) {
                        Icon(icon, contentDescription = null, tint = ServiceType.UNRAID.primaryColor, modifier = Modifier.size(20.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                    }
                    Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                }
            }
            content()
        }
    }
}

private fun unraidBrush(accent: Color): Brush {
    return Brush.verticalGradient(
        listOf(
            accent.copy(alpha = 0.10f),
            Color.Transparent,
            Color.Transparent
        )
    )
}
