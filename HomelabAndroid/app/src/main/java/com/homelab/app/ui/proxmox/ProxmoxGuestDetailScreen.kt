package com.homelab.app.ui.proxmox

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.StarBorder
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.*
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.MeterRow
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.TileCard
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusPurple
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

private enum class GuestTab(
    val label: String,
    val icon: androidx.compose.ui.graphics.vector.ImageVector,
) {
    OVERVIEW("Overview", Icons.Default.Info),
    SNAPSHOTS("Snapshots", Icons.Default.PhotoCamera),
    CONSOLE("Console", Icons.Default.DesktopWindows),
    LOGS("Logs", Icons.AutoMirrored.Filled.ListAlt),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxGuestDetailScreen(
    initialNode: String,
    vmid: Int,
    isQemu: Boolean,
    onNavigateBack: () -> Unit,
    onNavigateToTaskLog: ((String, String) -> Unit)? = null,
    onNavigateToConsole: ((String, Int, Boolean) -> Unit)? = null,
    onNavigateToConfig: ((String, Int, Boolean) -> Unit)? = null,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val resolvedNode by viewModel.resolvedNode.collectAsStateWithLifecycle()
    val node = resolvedNode ?: initialNode
    val migration by viewModel.migration.collectAsStateWithLifecycle()
    val migrating = migration is UiState.Loading
    val guestDetailState by viewModel.guestDetailState.collectAsStateWithLifecycle()
    val favoriteIds by viewModel.favoriteIds.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    val guestColor = if (isQemu) serviceColor else StatusGreen
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    var selectedTabIndex by remember { mutableIntStateOf(0) }

    var showCreateSnapshotDialog by remember { mutableStateOf(false) }
    var snapshotName by remember { mutableStateOf("") }
    var snapshotDescription by remember { mutableStateOf("") }

    var showCloneDialog by remember { mutableStateOf(false) }
    var cloneNewId by remember { mutableStateOf("") }
    var cloneName by remember { mutableStateOf("") }
    var cloneFullClone by remember { mutableStateOf(true) }
    var cloneTargetNode by remember { mutableStateOf("") }
    var cloneTargetStorage by remember { mutableStateOf("") }

    var showMigrateDialog by androidx.compose.runtime.saveable
        .rememberSaveable { mutableStateOf(false) }
    var migrateTargetNode by androidx.compose.runtime.saveable
        .rememberSaveable { mutableStateOf("") }
    var migrateOnline by remember { mutableStateOf(false) }

    val actionResultState by viewModel.actionResultState.collectAsStateWithLifecycle()
    var cloneSuccessMessage by remember { mutableStateOf<String?>(null) }
    var cloneErrorMessage by remember { mutableStateOf<String?>(null) }
    var actionSuccessMessage by remember { mutableStateOf<String?>(null) }
    var actionErrorMessage by remember { mutableStateOf<String?>(null) }

    var showEditNotesDialog by remember { mutableStateOf(false) }
    var editNotesText by remember { mutableStateOf("") }
    var editNotesLoaded by remember { mutableStateOf(false) }

    LaunchedEffect(migration) {
        if (migration is UiState.Success) {
            showMigrateDialog = false
            viewModel.clearMigration()
        }
    }

    val resources = LocalContext.current.resources
    LaunchedEffect(actionResultState) {
        when (actionResultState) {
            is UiState.Success<*> -> {
                val data = (actionResultState as UiState.Success<String>).data
                if (data.startsWith("UPID:")) {
                    actionSuccessMessage = resources.getString(R.string.proxmox_task_started, data)
                } else {
                    cloneSuccessMessage = data
                }
                viewModel.clearActionResult()
                viewModel.fetchGuestDetail(node, vmid, isQemu)
            }
            is UiState.Error -> {
                val msg = (actionResultState as UiState.Error).message
                if (msg.contains("Action failed")) {
                    actionErrorMessage = msg
                } else {
                    cloneErrorMessage = msg
                }
                viewModel.clearActionResult()
            }
            else -> {}
        }
    }

    LaunchedEffect(node, vmid, isQemu) {
        viewModel.fetchGuestDetail(node, vmid, isQemu)
    }

    val guestConfigState by viewModel.guestConfigState.collectAsStateWithLifecycle()

    LaunchedEffect(showEditNotesDialog, guestConfigState) {
        if (showEditNotesDialog && guestConfigState is UiState.Success && !editNotesLoaded) {
            val config = (guestConfigState as UiState.Success<Map<String, String>>).data
            editNotesText = config["description"] ?: ""
            editNotesLoaded = true
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            Column {
                TopAppBar(
                    title = { Text(if (isQemu) "VM $vmid" else "CT $vmid") },
                    navigationIcon = {
                        IconButton(onClick = onNavigateBack) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                        }
                    },
                    actions = {
                        val isFav = favoriteIds.contains("$node-${if (isQemu) "vm" else "lxc"}-$vmid")
                        IconButton(onClick = { viewModel.toggleFavorite(node, vmid, isQemu) }) {
                            Icon(
                                if (isFav) Icons.Default.Star else Icons.Outlined.StarBorder,
                                contentDescription = if (isFav) "Remove from favorites" else "Add to favorites",
                                tint = if (isFav) StatusOrange else StatusGray,
                            )
                        }
                        IconButton(onClick = { viewModel.fetchGuestDetail(node, vmid, isQemu) }) {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                )
                PrimaryTabRow(
                    selectedTabIndex = selectedTabIndex,
                    containerColor = Color.Transparent,
                    contentColor = guestColor,
                ) {
                    GuestTab.entries.forEachIndexed { index, tab ->
                        Tab(
                            selected = selectedTabIndex == index,
                            onClick = { selectedTabIndex = index },
                            text = { Text(tab.label, style = MaterialTheme.typography.bodySmall) },
                            icon = { Icon(tab.icon, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = guestDetailState) {
                is UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchGuestDetail(node, vmid, isQemu) },
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchGuestDetail(node, vmid, isQemu) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    val data = state.data
                    when (selectedTabIndex) {
                        0 ->
                            GuestOverviewTab(
                                data = data,
                                node = node,
                                isQemu = isQemu,
                                guestColor = guestColor,
                                isDark = isDark,
                                isRefreshing = isRefreshing,
                                onRefresh = {
                                    isRefreshing = true
                                    scope.launch {
                                        viewModel.fetchGuestDetail(node, vmid, isQemu)
                                        isRefreshing = false
                                    }
                                },
                                onAction = { action -> viewModel.performAction(action, node, data.vmid, isQemu) },
                                onNavigateToConsole = onNavigateToConsole,
                                onNavigateToConfig = onNavigateToConfig,
                                onCloneClick = {
                                    cloneNewId = ""
                                    cloneName = ""
                                    cloneFullClone = true
                                    cloneTargetNode = ""
                                    cloneTargetStorage = ""
                                    showCloneDialog = true
                                },
                                onMigrateClick = {
                                    migrateTargetNode = ""
                                    migrateOnline = false
                                    showMigrateDialog = true
                                },
                                onEditNotesClick = {
                                    editNotesText = ""
                                    editNotesLoaded = false
                                    showEditNotesDialog = true
                                    viewModel.fetchGuestConfig(node, data.vmid, isQemu)
                                },
                            )
                        1 ->
                            GuestSnapshotsTab(
                                snapshots = data.snapshots,
                                guestColor = guestColor,
                                isDark = isDark,
                                onCreateSnapshot = { showCreateSnapshotDialog = true },
                                onDelete = { viewModel.deleteSnapshot(node, data.vmid, isQemu, it) },
                                onRollback = { viewModel.rollbackSnapshot(node, data.vmid, isQemu, it) },
                            )
                        2 ->
                            GuestConsoleTab(
                                node = node,
                                vmid = vmid,
                                isQemu = isQemu,
                                onNavigateToFullConsole = onNavigateToConsole,
                                viewModel = viewModel,
                            )
                        3 ->
                            GuestLogsTab(
                                node = node,
                                vmid = data.vmid,
                                isQemu = isQemu,
                                onNavigateToTaskLog = onNavigateToTaskLog,
                                viewModel = viewModel,
                            )
                    }
                }
            }
        }

        // Create Snapshot Dialog
        if (showCreateSnapshotDialog) {
            AlertDialog(
                onDismissRequest = { showCreateSnapshotDialog = false },
                title = { Text(stringResource(R.string.proxmox_snapshot_create)) },
                text = {
                    Column {
                        OutlinedTextField(
                            value = snapshotName,
                            onValueChange = { snapshotName = it },
                            label = { Text(stringResource(R.string.proxmox_snapshot_name)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = snapshotDescription,
                            onValueChange = { snapshotDescription = it },
                            label = { Text(stringResource(R.string.proxmox_description)) },
                            modifier = Modifier.fillMaxWidth(),
                            maxLines = 3,
                            shape = FieldShape,
                        )
                    }
                },
                confirmButton = {
                    TextButton(
                        onClick = {
                            if (snapshotName.isNotBlank()) {
                                viewModel.createSnapshot(node, vmid, isQemu, snapshotName.trim(), snapshotDescription.trim())
                                snapshotName = ""
                                snapshotDescription = ""
                                showCreateSnapshotDialog = false
                            }
                        },
                        enabled = snapshotName.isNotBlank(),
                    ) {
                        Text(stringResource(R.string.proxmox_create))
                    }
                },
                dismissButton = {
                    TextButton(onClick = {
                        showCreateSnapshotDialog = false
                        snapshotName = ""
                        snapshotDescription = ""
                    }) {
                        Text(stringResource(R.string.proxmox_cancel))
                    }
                },
            )
        }

        // Clone Dialog
        if (showCloneDialog) {
            AlertDialog(
                onDismissRequest = { showCloneDialog = false },
                title = { Text("${stringResource(R.string.proxmox_clone)} ${if (isQemu) "VM" else "CT"} $vmid") },
                text = {
                    Column {
                        OutlinedTextField(
                            value = cloneNewId,
                            onValueChange = { cloneNewId = it.filter { c -> c.isDigit() } },
                            label = { Text(stringResource(R.string.proxmox_new_id)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = cloneName,
                            onValueChange = { cloneName = it },
                            label = { Text(stringResource(R.string.proxmox_name)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                        Spacer(Modifier.height(8.dp))
                        Row(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                stringResource(R.string.proxmox_full_clone),
                                style = MaterialTheme.typography.bodyMedium,
                            )
                            Checkbox(checked = cloneFullClone, onCheckedChange = { cloneFullClone = it })
                        }
                        Spacer(Modifier.height(4.dp))
                        OutlinedTextField(
                            value = cloneTargetNode,
                            onValueChange = { cloneTargetNode = it },
                            label = { Text(stringResource(R.string.proxmox_target_node)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = cloneTargetStorage,
                            onValueChange = { cloneTargetStorage = it },
                            label = { Text(stringResource(R.string.proxmox_target_storage)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                    }
                },
                confirmButton = {
                    TextButton(
                        onClick = {
                            val newIdInt = cloneNewId.toIntOrNull()
                            if (newIdInt != null && cloneName.isNotBlank()) {
                                if (isQemu) {
                                    viewModel.cloneVM(
                                        node = node,
                                        vmid = vmid,
                                        newId = newIdInt,
                                        name = cloneName.trim(),
                                        fullClone = cloneFullClone,
                                        targetNode = cloneTargetNode.takeIf { it.isNotBlank() },
                                        targetStorage = cloneTargetStorage.takeIf { it.isNotBlank() },
                                    ) { showCloneDialog = false }
                                } else {
                                    viewModel.cloneLXC(
                                        node = node,
                                        vmid = vmid,
                                        newId = newIdInt,
                                        name = cloneName.trim(),
                                        targetNode = cloneTargetNode.takeIf { it.isNotBlank() },
                                        targetStorage = cloneTargetStorage.takeIf { it.isNotBlank() },
                                    ) { showCloneDialog = false }
                                }
                            }
                        },
                        enabled = cloneNewId.isNotBlank() && cloneName.isNotBlank(),
                    ) {
                        Text(stringResource(R.string.proxmox_clone))
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showCloneDialog = false }) {
                        Text(stringResource(R.string.proxmox_cancel))
                    }
                },
            )
        }

        // Migrate Dialog
        if (showMigrateDialog) {
            AlertDialog(
                onDismissRequest = {
                    if (!migrating) {
                        viewModel.clearMigration()
                        showMigrateDialog = false
                    }
                },
                title = { Text("${stringResource(R.string.proxmox_migrate)} ${if (isQemu) "VM" else "CT"} $vmid") },
                text = {
                    Column {
                        OutlinedTextField(
                            enabled = !migrating,
                            value = migrateTargetNode,
                            onValueChange = { migrateTargetNode = it },
                            label = { Text(stringResource(R.string.proxmox_target_node_label)) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = FieldShape,
                        )
                        if (isQemu) {
                            Spacer(Modifier.height(8.dp))
                            Row(
                                Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    stringResource(R.string.proxmox_online_migration),
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                                Checkbox(enabled = !migrating, checked = migrateOnline, onCheckedChange = { migrateOnline = it })
                            }
                        }
                        (migration as? UiState.Error)?.let {
                            Text(it.message, color = MaterialTheme.colorScheme.error)
                        }
                    }
                },
                confirmButton = {
                    TextButton(
                        onClick = {
                            viewModel.migrateGuest(node, vmid, migrateTargetNode.trim(), isQemu, migrateOnline)
                        },
                        enabled = !migrating && migrateTargetNode.isNotBlank() && migrateTargetNode.trim() != node,
                    ) {
                        Text(if (migrating) stringResource(R.string.proxmox_migrating_label) else stringResource(R.string.proxmox_migrate))
                    }
                },
                dismissButton = {
                    TextButton(enabled = !migrating, onClick = {
                        viewModel.clearMigration()
                        showMigrateDialog = false
                    }) {
                        Text(stringResource(R.string.proxmox_cancel))
                    }
                },
            )
        }

        // Edit Notes Dialog
        if (showEditNotesDialog) {
            AlertDialog(
                onDismissRequest = { showEditNotesDialog = false },
                title = { Text("${stringResource(R.string.proxmox_edit_notes)} - ${if (isQemu) "VM" else "CT"} $vmid") },
                text = {
                    Column {
                        OutlinedTextField(
                            value = editNotesText,
                            onValueChange = { editNotesText = it },
                            label = { Text(stringResource(R.string.proxmox_notes)) },
                            modifier = Modifier.fillMaxWidth(),
                            maxLines = 8,
                            minLines = 4,
                            shape = FieldShape,
                        )
                    }
                },
                confirmButton = {
                    TextButton(
                        onClick = {
                            viewModel.updateGuestDescription(
                                node = node,
                                vmid = vmid,
                                isQemu = isQemu,
                                description = editNotesText.trim(),
                            ) {
                                showEditNotesDialog = false
                            }
                        },
                    ) {
                        Text(stringResource(R.string.proxmox_save))
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showEditNotesDialog = false }) {
                        Text(stringResource(R.string.proxmox_cancel))
                    }
                },
            )
        }

        // Clone Success/Error Alerts
        cloneSuccessMessage?.let { msg ->
            AlertDialog(
                onDismissRequest = { cloneSuccessMessage = null },
                title = { Text(stringResource(R.string.proxmox_task_started_title)) },
                text = { Text(stringResource(R.string.proxmox_clone_started, msg)) },
                confirmButton = {
                    TextButton(onClick = { cloneSuccessMessage = null }) {
                        Text(stringResource(R.string.proxmox_ok))
                    }
                },
            )
        }
        cloneErrorMessage?.let { msg ->
            AlertDialog(
                onDismissRequest = { cloneErrorMessage = null },
                title = { Text(stringResource(R.string.proxmox_error_status)) },
                text = { Text(msg, color = StatusRed) },
                confirmButton = {
                    TextButton(onClick = { cloneErrorMessage = null }) {
                        Text(stringResource(R.string.proxmox_ok))
                    }
                },
            )
        }
    }
}

// ---------------------------------------------------------------------------
// Overview Tab
// ---------------------------------------------------------------------------
@Composable
private fun GuestOverviewTab(
    data: ProxmoxGuestDetailData,
    node: String,
    isQemu: Boolean,
    guestColor: Color,
    isDark: Boolean,
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    onAction: (ProxmoxGuestAction) -> Unit,
    onNavigateToConsole: ((String, Int, Boolean) -> Unit)?,
    onNavigateToConfig: ((String, Int, Boolean) -> Unit)?,
    onCloneClick: () -> Unit,
    onMigrateClick: () -> Unit,
    onEditNotesClick: () -> Unit,
) {
    PullToRefreshBox(
        isRefreshing = isRefreshing,
        onRefresh = onRefresh,
        modifier = Modifier.fillMaxSize(),
    ) {
        LazyColumn(
            modifier = Modifier.animateContentSize(),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // Header Card
            item {
                PanelCard {
                    Column(Modifier.padding(16.dp)) {
                        Row(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(
                                    if (isQemu) Icons.Default.Computer else Icons.Default.Storage,
                                    contentDescription = null,
                                    tint = if (data.isRunning) guestColor else StatusGray,
                                    modifier = Modifier.size(24.dp),
                                )
                                Spacer(Modifier.width(10.dp))
                                Column {
                                    Text(
                                        data.name,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        style = MaterialTheme.typography.titleLarge,
                                    )
                                    Text(
                                        "${stringResource(R.string.proxmox_node_label)}: $node",
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                }
                            }
                            StatusBadge(
                                if (data.isRunning) StatusTone.Ok else StatusTone.Unknown,
                                if (data.isRunning) {
                                    stringResource(R.string.proxmox_running_task)
                                } else if (data.isStopped) {
                                    stringResource(R.string.proxmox_stopped)
                                } else {
                                    stringResource(R.string.proxmox_unknown_status)
                                },
                            )
                        }
                        Spacer(Modifier.height(8.dp))
                        if (data.uptime != "-") {
                            Text(
                                "${stringResource(R.string.proxmox_uptime)}: ${data.uptime}",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                }
            }

            // Resource Bars
            item {
                PanelCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            stringResource(R.string.proxmox_ha_resources),
                            style = MaterialTheme.typography.titleSmall,
                        )
                        Spacer(Modifier.height(12.dp))
                        MeterRow(stringResource(R.string.proxmox_cpu), data.cpuPercent, accent = guestColor)
                        Spacer(Modifier.height(10.dp))
                        MeterRow(stringResource(R.string.proxmox_ram), data.memPercent, accent = guestColor)
                        Spacer(Modifier.height(10.dp))
                        MeterRow(stringResource(R.string.proxmox_disk_label), data.diskPercent, accent = guestColor, capacity = true)
                    }
                }
            }

            // Action Buttons
            if (data.isRunning || data.isStopped) {
                item {
                    PanelCard {
                        Column(Modifier.padding(16.dp)) {
                            Text(
                                stringResource(R.string.proxmox_actions),
                                style = MaterialTheme.typography.titleSmall,
                            )
                            Spacer(Modifier.height(8.dp))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                if (data.isStopped) {
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_start),
                                        icon = Icons.Default.PlayArrow,
                                        color = StatusGreen,
                                        onClick = { onAction(ProxmoxGuestAction.START) },
                                        modifier = Modifier.weight(1f),
                                    )
                                } else {
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_shutdown),
                                        icon = Icons.Default.PowerSettingsNew,
                                        color = StatusOrange,
                                        onClick = { onAction(ProxmoxGuestAction.SHUTDOWN) },
                                        modifier = Modifier.weight(1f),
                                    )
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_stop),
                                        icon = Icons.Default.Stop,
                                        color = StatusRed,
                                        onClick = { onAction(ProxmoxGuestAction.STOP) },
                                        modifier = Modifier.weight(1f),
                                    )
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_reboot),
                                        icon = Icons.Default.RestartAlt,
                                        color = StatusBlue,
                                        onClick = { onAction(ProxmoxGuestAction.REBOOT) },
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Console & Config Buttons
            if (data.isRunning) {
                item {
                    PanelCard {
                        Column(Modifier.padding(16.dp)) {
                            Text(
                                stringResource(R.string.proxmox_tools),
                                style = MaterialTheme.typography.titleSmall,
                            )
                            Spacer(Modifier.height(8.dp))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                if (onNavigateToConsole != null) {
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_console),
                                        icon = Icons.Default.DesktopWindows,
                                        color = guestColor,
                                        onClick = { onNavigateToConsole(node, data.vmid, isQemu) },
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                                if (onNavigateToConfig != null) {
                                    ActionButton(
                                        label = stringResource(R.string.proxmox_edit_config),
                                        icon = Icons.Default.Settings,
                                        color = guestColor,
                                        onClick = { onNavigateToConfig(node, data.vmid, isQemu) },
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                ActionButton(
                                    label = stringResource(R.string.proxmox_clone),
                                    icon = Icons.Default.ContentCopy,
                                    color = guestColor,
                                    onClick = onCloneClick,
                                    modifier = Modifier.weight(1f),
                                )
                                ActionButton(
                                    label = stringResource(R.string.proxmox_migrate),
                                    icon = Icons.Default.SwapHoriz,
                                    color = guestColor,
                                    onClick = onMigrateClick,
                                    modifier = Modifier.weight(1f),
                                )
                            }
                            Spacer(Modifier.height(8.dp))
                            Row(Modifier.fillMaxWidth()) {
                                ActionButton(
                                    label = stringResource(R.string.proxmox_edit_notes),
                                    icon = Icons.Default.EditNote,
                                    color = guestColor,
                                    onClick = onEditNotesClick,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Snapshots Tab
// ---------------------------------------------------------------------------
@Composable
private fun GuestSnapshotsTab(
    snapshots: List<ProxmoxSnapshot>,
    guestColor: Color,
    isDark: Boolean,
    onCreateSnapshot: () -> Unit,
    onDelete: (String) -> Unit,
    onRollback: (String) -> Unit,
) {
    PullToRefreshBox(
        isRefreshing = false,
        onRefresh = {},
        modifier = Modifier.fillMaxSize(),
    ) {
        LazyColumn(
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        "${stringResource(R.string.proxmox_snapshots)} (${snapshots.size})",
                        style = MaterialTheme.typography.labelLarge,
                    )
                    TextButton(onClick = onCreateSnapshot) {
                        Text(
                            stringResource(R.string.proxmox_create),
                            color = guestColor,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
            if (snapshots.isEmpty()) {
                item {
                    PanelCard {
                        Text(
                            stringResource(R.string.proxmox_empty_snapshots),
                            Modifier.padding(16.dp),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            } else {
                items(snapshots, key = { it.name }) { snapshot ->
                    SnapshotRow(
                        snapshot = snapshot,
                        isDark = isDark,
                        onDelete = { onDelete(snapshot.name) },
                        onRollback = { onRollback(snapshot.name) },
                    )
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Console Tab
// ---------------------------------------------------------------------------
@Composable
private fun GuestConsoleTab(
    node: String,
    vmid: Int,
    isQemu: Boolean,
    onNavigateToFullConsole: ((String, Int, Boolean) -> Unit)?,
    viewModel: ProxmoxViewModel,
) {
    var consoleInitialized by remember { mutableStateOf(false) }
    val vncTicketState by viewModel.vncTicketState.collectAsStateWithLifecycle()
    var webViewReady by remember { mutableStateOf(false) }
    var loadingError by remember { mutableStateOf<String?>(null) }
    var sslError by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (!consoleInitialized) {
            viewModel.fetchVncTicket(node, vmid, isQemu)
            consoleInitialized = true
        }
    }

    val context = androidx.compose.ui.platform.LocalContext.current

    Column(modifier = Modifier.fillMaxSize()) {
        if (onNavigateToFullConsole != null) {
            Row(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.End,
            ) {
                TextButton(onClick = { onNavigateToFullConsole(node, vmid, isQemu) }) {
                    Icon(Icons.AutoMirrored.Filled.OpenInNew, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(stringResource(R.string.proxmox_full_console))
                }
            }
        }

        Box(modifier = Modifier.fillMaxSize().padding(bottom = if (onNavigateToFullConsole != null) 0.dp else 0.dp)) {
            when (val state = vncTicketState) {
                is UiState.Idle,
                is UiState.Loading,
                is UiState.Offline,
                -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    StateMessage(
                        icon = Icons.Default.Error,
                        title = stringResource(R.string.proxmox_failed_fetch_vnc_ticket),
                        message = state.message,
                        tint = StatusTone.Error.color,
                        iconContainer = StatusTone.Error.containerColor,
                    ) {
                        Button(onClick = { viewModel.fetchVncTicket(node, vmid, isQemu) }, shape = FieldShape) {
                            Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text(stringResource(R.string.proxmox_retry))
                        }
                    }
                }
                is UiState.Success -> {
                    val ticketData = state.data

                    if (sslError) {
                        StateMessage(
                            icon = Icons.Default.Warning,
                            title = stringResource(R.string.proxmox_ssl_error),
                            message = "The WebView could not verify the server's SSL certificate.",
                            tint = StatusTone.Warning.color,
                            iconContainer = StatusTone.Warning.containerColor,
                        ) {
                            Button(
                                onClick = {
                                    viewModel.fetchVncTicket(node, vmid, isQemu)
                                    sslError = false
                                },
                                shape = FieldShape,
                            ) {
                                Text(stringResource(R.string.proxmox_retry))
                            }
                        }
                    } else if (loadingError != null) {
                        StateMessage(
                            icon = Icons.Default.Error,
                            title = stringResource(R.string.proxmox_console_failed),
                            message = loadingError!!,
                            tint = StatusTone.Error.color,
                            iconContainer = StatusTone.Error.containerColor,
                        ) {
                            Button(
                                onClick = {
                                    viewModel.fetchVncTicket(node, vmid, isQemu)
                                    loadingError = null
                                },
                                shape = FieldShape,
                            ) {
                                Text(stringResource(R.string.proxmox_retry))
                            }
                        }
                    } else {
                        AndroidView(
                            factory = { ctx ->
                                android.webkit.WebView(ctx).apply {
                                    settings.javaScriptEnabled = true
                                    settings.domStorageEnabled = true
                                    settings.useWideViewPort = true
                                    settings.loadWithOverviewMode = true
                                    settings.setSupportZoom(true)
                                    settings.builtInZoomControls = true
                                    settings.displayZoomControls = false
                                    webViewClient =
                                        object : android.webkit.WebViewClient() {
                                            override fun onPageStarted(
                                                view: android.webkit.WebView?,
                                                url: String?,
                                                favicon: android.graphics.Bitmap?,
                                            ) {
                                                super.onPageStarted(view, url, favicon)
                                                loadingError = null
                                                sslError = false
                                            }

                                            override fun onPageFinished(
                                                view: android.webkit.WebView?,
                                                url: String?,
                                            ) {
                                                super.onPageFinished(view, url)
                                                webViewReady = true
                                            }

                                            override fun onReceivedError(
                                                view: android.webkit.WebView?,
                                                request: android.webkit.WebResourceRequest?,
                                                error: android.webkit.WebResourceError?,
                                            ) {
                                                super.onReceivedError(view, request, error)
                                                if (request?.isForMainFrame == true) {
                                                    loadingError =
                                                        error?.description?.toString() ?: context.getString(R.string.error_unknown)
                                                }
                                            }

                                            @Suppress("DEPRECATION")
                                            override fun onReceivedSslError(
                                                view: android.webkit.WebView?,
                                                handler: android.webkit.SslErrorHandler?,
                                                error: android.net.http.SslError?,
                                            ) {
                                                super.onReceivedSslError(view, handler, error)
                                                sslError = true
                                                handler?.cancel()
                                            }
                                        }
                                    val secure = if (ticketData.baseUrl.startsWith("https://", true)) "; Secure" else ""
                                    android.webkit.CookieManager.getInstance().apply {
                                        setAcceptCookie(true)
                                        setCookie(ticketData.baseUrl, "PVEAuthCookie=${ticketData.ticket}; Path=/$secure")
                                    }
                                    loadUrl(ticketData.buildConsoleUrl())
                                }
                            },
                            modifier = Modifier.fillMaxSize(),
                        )

                        if (!webViewReady && loadingError == null && !sslError) {
                            LoadingScreen()
                        }
                    }
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Logs Tab
// ---------------------------------------------------------------------------
@Composable
private fun GuestLogsTab(
    node: String,
    vmid: Int,
    isQemu: Boolean,
    onNavigateToTaskLog: ((String, String) -> Unit)?,
    viewModel: ProxmoxViewModel,
) {
    Column(
        modifier =
            Modifier
                .fillMaxSize()
                .padding(16.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.proxmox_task_log_title), style = MaterialTheme.typography.labelLarge)
        }
        Spacer(Modifier.height(12.dp))

        TileCard {
            Column(
                modifier = Modifier.padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Icon(
                    Icons.AutoMirrored.Filled.ListAlt,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(48.dp),
                )
                Spacer(Modifier.height(12.dp))
                Text(
                    "View the full task log for this ${if (isQemu) "VM" else "container"}.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
                Spacer(Modifier.height(16.dp))
                if (onNavigateToTaskLog != null) {
                    // Note: Task log navigation requires a valid UPID.
                    // This button navigates to the task list for the current node where user can select a specific task.
                    Text(
                        stringResource(R.string.proxmox_task_log_hint),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                } else {
                    Text(
                        "Task log navigation not available",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun ActionButton(
    label: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    color: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    ActionTile(icon = icon, label = label, onClick = onClick, modifier = modifier, tint = color)
}

@Composable
private fun SnapshotRow(
    snapshot: ProxmoxSnapshot,
    isDark: Boolean,
    onDelete: () -> Unit,
    onRollback: () -> Unit,
) {
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var showRollbackConfirm by remember { mutableStateOf(false) }

    PanelCard {
        Column(Modifier.padding(12.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = StatusPurple, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Column(Modifier.weight(1f)) {
                    Text(snapshot.name, style = MaterialTheme.typography.labelMedium)
                    if (!snapshot.description.isNullOrBlank()) {
                        Text(
                            snapshot.description,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    Text(
                        snapshot.formattedTime,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                if (snapshot.vmstate == 1) {
                    Text(
                        stringResource(R.string.proxmox_ram),
                        color = StatusBlue,
                        style = MaterialTheme.typography.labelSmall,
                    )
                }
                Spacer(Modifier.width(4.dp))
                IconButton(onClick = { showRollbackConfirm = true }, modifier = Modifier.size(32.dp)) {
                    Icon(
                        Icons.Default.RestartAlt,
                        contentDescription = stringResource(R.string.proxmox_rollback_action),
                        tint = StatusOrange,
                        modifier = Modifier.size(16.dp),
                    )
                }
                IconButton(onClick = { showDeleteConfirm = true }, modifier = Modifier.size(32.dp)) {
                    Icon(
                        Icons.Default.Delete,
                        contentDescription = stringResource(R.string.proxmox_delete),
                        tint = StatusRed,
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
        }
    }

    if (showDeleteConfirm) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            title = { Text(stringResource(R.string.proxmox_delete_snapshot)) },
            text = { Text(stringResource(R.string.proxmox_delete_snapshot_confirm, snapshot.name.toString())) },
            confirmButton = {
                TextButton(onClick = {
                    onDelete()
                    showDeleteConfirm = false
                }) {
                    Text(stringResource(R.string.proxmox_delete), color = StatusRed)
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) {
                    Text(stringResource(R.string.proxmox_cancel))
                }
            },
        )
    }

    if (showRollbackConfirm) {
        AlertDialog(
            onDismissRequest = { showRollbackConfirm = false },
            title = { Text(stringResource(R.string.proxmox_rollback_snapshot)) },
            text = { Text(stringResource(R.string.proxmox_rollback_confirm, snapshot.name.toString())) },
            confirmButton = {
                TextButton(onClick = {
                    onRollback()
                    showRollbackConfirm = false
                }) {
                    Text(stringResource(R.string.proxmox_rollback_action), color = StatusOrange)
                }
            },
            dismissButton = {
                TextButton(onClick = { showRollbackConfirm = false }) {
                    Text(stringResource(R.string.proxmox_cancel))
                }
            },
        )
    }
}
