package com.homelab.app.ui.unraid

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.UnraidDashboardSnapshot
import com.homelab.app.data.repository.UnraidDisk
import com.homelab.app.data.repository.unraidBytes
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.CapacityFigures
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.theme.Spacing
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
fun UnraidDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: UnraidViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.UNRAID.primaryColor

    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val error by viewModel.actionError.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(error) {
        error?.let {
            snackbar.showSnackbar(it)
            viewModel.clearActionError()
        }
    }
    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_unraid),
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
                    .background(unraidBrush(accent))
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
                    UnraidContent(
                        data = state.data,
                        controls = viewModel,
                        enabled = !busy && !isRefreshing,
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
private fun UnraidContent(
    data: UnraidDashboardSnapshot,
    controls: UnraidViewModel,
    enabled: Boolean,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val context = LocalContext.current
    val unavailable = stringResource(R.string.unraid_unavailable)
    val errors = stringResource(R.string.unraid_errors)
    val accent = ServiceType.UNRAID.primaryColor

    fun bytes(value: Double?) = value?.let { ResourceFormatters.formatBytes(it, context) } ?: "—"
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
                label = stringResource(R.string.unraid_instance_label),
            )
        }

        val capacity = data.array?.capacity?.kilobytes
        item {
            val used = capacity?.used.unraidBytes()
            val total = capacity?.total.unraidBytes()
            HomelabPanel(
                title = stringResource(R.string.unraid_array),
                icon = Icons.Default.Storage,
                accent = accent,
                trailing = data.array?.state?.let { state -> { StatusBadge(arrayTone(state), state) } },
            ) {
                if (data.array == null) {
                    PanelNote(unavailable)
                } else {
                    CapacityFigures(used = bytes(used), total = bytes(total), fraction = fractionOf(used, total), accent = accent)
                    val check = data.array.parityCheckStatus
                    if (check != null) {
                        val progress = if (check.running || check.paused) check.progress?.let { " · $it%" } else null
                        PanelRow(title = stringResource(R.string.unraid_check), detail = check.status + progress.orEmpty())
                    }
                    FlowRow {
                        when (data.array.state) {
                            "STOPPED" -> Control(R.string.unraid_start_array, enabled) { controls.setArrayState(true) }
                            "STARTED" -> {
                                Control(R.string.unraid_stop_array, enabled, stringResource(R.string.unraid_confirm_array)) {
                                    controls.setArrayState(false)
                                }
                                if (check != null) {
                                    if (check.running || check.paused) {
                                        if (check.paused) {
                                            Control(R.string.portainer_resume, enabled) { controls.parityAction("resume") }
                                        } else {
                                            Control(R.string.portainer_pause, enabled) { controls.parityAction("pause") }
                                        }
                                        Control(R.string.cancel, enabled, stringResource(R.string.unraid_confirm_cancel)) {
                                            controls.parityAction("cancel")
                                        }
                                    } else {
                                        Control(R.string.unraid_start_check, enabled) { controls.parityAction("start") }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        fun disks(
            title: Int,
            rows: List<UnraidDisk>?,
        ) = item {
            UnraidList(title, rows, accent) { disk ->
                val size = bytes(disk.size?.content.unraidBytes())
                val temperature = disk.temp?.let { "$it °C" } ?: "—"
                val identity = listOfNotNull(disk.name, disk.device).joinToString(" · ")
                PanelRow(
                    title = identity.ifBlank { disk.type },
                    detail = "$size · $temperature · $errors: ${disk.numErrors?.content ?: "—"}",
                    trailing = { StatusMark(diskTone(disk), disk.status ?: "—") },
                )
            }
        }
        disks(R.string.unraid_parity, data.array?.parities)
        disks(R.string.unraid_data, data.array?.disks)
        disks(R.string.unraid_cache, data.array?.caches)
        item {
            UnraidList(R.string.unraid_docker, data.containers, accent) { container ->
                val state = if (container.status?.contains("Paused", ignoreCase = true) == true) "PAUSED" else container.state
                PanelRow(
                    title = container.displayName ?: container.image ?: "—",
                    detail = container.status,
                    trailing = { StatusMark(workloadTone(state), state) },
                )
                FlowRow {
                    fun send(action: String) = controls.containerAction(container.id, action)
                    when (state) {
                        "EXITED" -> Control(R.string.portainer_start, enabled) { send("start") }
                        "PAUSED" -> Control(R.string.portainer_resume, enabled) { send("unpause") }
                        "RUNNING" -> {
                            Control(R.string.portainer_stop, enabled) { send("stop") }
                            Control(R.string.portainer_restart, enabled) { send("restart") }
                            Control(R.string.portainer_pause, enabled) { send("pause") }
                        }
                    }
                }
            }
        }
        item {
            UnraidList(R.string.truenas_virtual_machines, data.domains, accent) { vm ->
                PanelRow(title = vm.name ?: "—", trailing = { StatusMark(workloadTone(vm.state), vm.state) })
                androidx.compose.runtime.key(vm.id) {
                    FlowRow {
                        fun send(action: String) = controls.vmAction(vm.id, action)
                        when (vm.state) {
                            "SHUTOFF" -> Control(R.string.portainer_start, enabled) { send("start") }
                            "RUNNING", "PAUSED" -> {
                                if (vm.state == "RUNNING") {
                                    Control(R.string.portainer_pause, enabled) { send("pause") }
                                } else {
                                    Control(R.string.portainer_resume, enabled) { send("resume") }
                                }
                                val name = vm.name ?: vm.id
                                Control(R.string.portainer_stop, enabled, stringResource(R.string.unraid_confirm_stop, name)) {
                                    send("stop")
                                }
                                Control(R.string.unraid_force_stop, enabled, stringResource(R.string.unraid_confirm_force, name)) {
                                    send("forceStop")
                                }
                            }
                        }
                    }
                }
            }
        }
        item {
            HomelabPanel(title = stringResource(R.string.truenas_system), icon = Icons.Default.Dns, accent = accent) {
                val info = data.info
                if (info == null) {
                    PanelNote(unavailable)
                } else {
                    val os = info.os
                    Text(os?.hostname ?: "—", style = MaterialTheme.typography.titleLarge)
                    PanelNote(listOfNotNull(os?.platform, os?.distro, os?.release).joinToString(" ").ifBlank { "—" })
                    PanelNote(
                        listOfNotNull(
                            info.cpu?.brand,
                            info.cpu?.cores?.let {
                                stringResource(R.string.unraid_cores, it)
                            },
                        ).joinToString(" · ").ifBlank { "—" },
                    )
                    val ram =
                        info.memory
                            ?.layout
                            ?.takeIf { it.isNotEmpty() }
                            ?.sumOf { it.size.content.toDoubleOrNull() ?: Double.NaN }
                    KeyValueRow(stringResource(R.string.truenas_memory), bytes(ram?.takeIf { it.isFinite() }))
                }
            }
        }
    }
}

/** A missing list (section not readable) and an empty one are told apart. */
@Composable
private fun <T> UnraidList(
    title: Int,
    rows: List<T>?,
    accent: Color,
    row: @Composable (T) -> Unit,
) {
    HomelabPanel(
        title = stringResource(title),
        accent = accent,
        trailing = rows?.takeIf { it.isNotEmpty() }?.let { list -> { PanelNote("${list.size}") } },
    ) {
        when {
            rows == null -> PanelNote(stringResource(R.string.unraid_unavailable))
            rows.isEmpty() -> PanelNote(stringResource(R.string.unraid_empty))
            else -> PanelRows(rows, row)
        }
    }
}

private fun fractionOf(
    used: Double?,
    total: Double?,
): Float? = if (used != null && total != null && total > 0.0) (used / total).toFloat() else null

private fun arrayTone(state: String): StatusTone =
    when (state.uppercase()) {
        "STARTED" -> StatusTone.Ok
        "STOPPED" -> StatusTone.Unknown
        else -> StatusTone.Warning
    }

private fun diskTone(disk: UnraidDisk): StatusTone =
    when (disk.status?.uppercase()) {
        "DISK_OK" -> StatusTone.Ok
        null, "DISK_NP" -> StatusTone.Unknown
        "DISK_DSBL", "DISK_NP_DSBL", "DISK_NP_MISSING", "DISK_WRONG" -> StatusTone.Error
        else -> StatusTone.Warning
    }

private fun workloadTone(state: String): StatusTone =
    when (state.uppercase()) {
        "RUNNING" -> StatusTone.Ok
        "CRASHED" -> StatusTone.Error
        else -> StatusTone.Unknown
    }

@Composable
private fun unraidBrush(accent: Color): Brush = servicePageBrush(isThemeDark(), accent)

@Composable
private fun Control(
    label: Int,
    enabled: Boolean,
    confirmation: String? = null,
    action: () -> Unit,
) {
    var confirming by remember(confirmation) { mutableStateOf(false) }
    TextButton(enabled = enabled, onClick = {
        if (confirmation == null) action() else confirming = true
    }) { Text(stringResource(label)) }
    if (confirming && confirmation != null) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text(confirmation) },
            confirmButton = {
                TextButton(enabled = enabled, onClick = {
                    confirming = false
                    action()
                }) { Text(stringResource(R.string.confirm), color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}
