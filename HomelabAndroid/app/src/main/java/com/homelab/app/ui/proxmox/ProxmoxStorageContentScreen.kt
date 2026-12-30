package com.homelab.app.ui.proxmox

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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxStorageContent
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePanelColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

private fun proxmoxCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxStorageContentScreen(
    node: String,
    storage: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val selection by viewModel.storageContentState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    val storageContentState =
        selection?.takeIf { it.node == node && it.storage == storage }?.content
            ?: UiState.Loading
    var isRefreshing by remember(node, storage) { mutableStateOf(false) }
    var showDeleteDialog by remember(node, storage) { mutableStateOf<ProxmoxStorageContent?>(null) }
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val resources = androidx.compose.ui.platform.LocalContext.current.resources

    LaunchedEffect(node, storage) {
        viewModel.fetchStorageContent(node, storage)
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text("${stringResource(R.string.proxmox_storage)}: $storage") },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchStorageContent(node, storage) }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (val state = storageContentState) {
                is UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Loading -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchStorageContent(node, storage) },
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchStorageContent(node, storage) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    val content = state.data
                    if (content.isEmpty()) {
                        StateMessage(
                            icon = Icons.Default.FolderOpen,
                            title = stringResource(R.string.proxmox_empty_storage),
                        )
                    } else {
                        PullToRefreshBox(
                            isRefreshing = isRefreshing,
                            onRefresh = {
                                isRefreshing = true
                                scope.launch {
                                    viewModel.fetchStorageContent(node, storage)
                                    isRefreshing = false
                                }
                            },
                            modifier = Modifier.fillMaxSize(),
                        ) {
                            LazyColumn(
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                items(content, key = { it.volid }) { item ->
                                    StorageContentRow(
                                        content = item,
                                        color = serviceColor,
                                        isDark = isDark,
                                        onDelete = { showDeleteDialog = item },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Delete confirmation dialog
    showDeleteDialog?.let { item ->
        AlertDialog(
            onDismissRequest = { showDeleteDialog = null },
            title = { Text(stringResource(R.string.proxmox_delete_volume)) },
            text = { Text(stringResource(R.string.proxmox_delete_warning, item.volid.toString())) },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.deleteStorageContent(
                            node = node,
                            storage = storage,
                            volume = item.volid,
                            onSuccess = {
                                scope.launch {
                                    snackbarHostState.showSnackbar(resources.getString(R.string.proxmox_volume_deleted))
                                }
                                showDeleteDialog = null
                            },
                        )
                    },
                ) {
                    Text(stringResource(R.string.proxmox_delete), color = StatusRed)
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteDialog = null }) {
                    Text(stringResource(R.string.proxmox_cancel))
                }
            },
        )
    }
}

@Composable
private fun StorageContentRow(
    content: ProxmoxStorageContent,
    color: Color,
    isDark: Boolean,
    onDelete: () -> Unit,
) {
    var showMenu by remember { mutableStateOf(false) }

    PanelCard {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            // Icon based on content type
            Icon(
                contentTypeIcon(content.content),
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(20.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        content.volid,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.labelMedium,
                    )
                    if (content.isProtected) {
                        Spacer(Modifier.width(6.dp))
                        Icon(
                            Icons.Default.Lock,
                            contentDescription = stringResource(R.string.proxmox_protected),
                            tint = StatusOrange,
                            modifier = Modifier.size(12.dp),
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        content.content ?: "-",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (content.vmid != null) {
                        Text(
                            "  VM: ${content.vmid}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    if (!content.format.isNullOrBlank()) {
                        Text(
                            "  Format: ${content.format}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                if (!content.notes.isNullOrBlank()) {
                    Text(
                        content.notes,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(content.formattedSize, style = MaterialTheme.typography.labelSmall)
                Box {
                    IconButton(
                        onClick = { showMenu = true },
                        modifier = Modifier.size(24.dp),
                    ) {
                        Icon(
                            Icons.Default.MoreVert,
                            contentDescription = stringResource(R.string.proxmox_actions),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                    DropdownMenu(
                        expanded = showMenu,
                        onDismissRequest = { showMenu = false },
                    ) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.proxmox_delete), color = StatusRed) },
                            leadingIcon = {
                                Icon(Icons.Default.Delete, contentDescription = null, tint = StatusRed, modifier = Modifier.size(18.dp))
                            },
                            onClick = {
                                showMenu = false
                                onDelete()
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun contentTypeIcon(contentType: String?): androidx.compose.ui.graphics.vector.ImageVector =
    when (contentType?.lowercase()) {
        "images" -> Icons.Default.Computer
        "iso" -> Icons.Default.DiscFull
        "backup", "vztmpl" -> Icons.Default.Folder
        "rootdir" -> Icons.Default.Storage
        else -> Icons.Default.Description
    }
