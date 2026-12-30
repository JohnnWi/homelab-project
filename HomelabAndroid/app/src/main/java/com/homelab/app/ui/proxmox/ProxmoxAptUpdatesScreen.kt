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
import com.homelab.app.data.remote.dto.proxmox.ProxmoxAptPackage
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.TileShape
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
fun ProxmoxAptUpdatesScreen(
    node: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val aptUpdatesState by viewModel.aptUpdatesState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(node) {
        viewModel.fetchAptUpdates(node)
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchAptUpdates(node)
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_system_updates)) },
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
                when (val state = aptUpdatesState) {
                    is UiState.Idle, is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = state.retryAction ?: { viewModel.fetchAptUpdates(node) },
                        )
                    }
                    is UiState.Success -> {
                        val packages = state.data
                        if (packages.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.CheckCircle,
                                title = stringResource(R.string.proxmox_system_up_to_date),
                                subtitle = stringResource(R.string.proxmox_no_updates, node),
                                iconTint = StatusGreen,
                            )
                        } else {
                            Column(modifier = Modifier.fillMaxSize()) {
                                // Summary bar
                                Surface(
                                    modifier = Modifier.fillMaxWidth(),
                                    color = serviceColor.copy(alpha = if (isDark) 0.12f else 0.08f),
                                ) {
                                    Row(
                                        modifier =
                                            Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 16.dp, vertical = 12.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(
                                                Icons.Default.Download,
                                                contentDescription = null,
                                                tint = serviceColor,
                                                modifier = Modifier.size(20.dp),
                                            )
                                            Spacer(Modifier.width(8.dp))
                                            Text(
                                                "${packages.size} package${if (packages.size != 1) "s" else ""} available",
                                                color = MaterialTheme.colorScheme.onSurface,
                                                style = MaterialTheme.typography.labelLarge,
                                            )
                                        }
                                        Text(
                                            "${stringResource(R.string.proxmox_node_label)}: $node",
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    }
                                }

                                LazyColumn(
                                    contentPadding = PaddingValues(16.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    items(packages, key = { "${it.`package`}-${it.version}" }) { pkg ->
                                        AptPackageCard(
                                            pkg = pkg,
                                            color = serviceColor,
                                            isDark = isDark,
                                        )
                                    }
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
private fun AptPackageCard(
    pkg: ProxmoxAptPackage,
    color: Color,
    isDark: Boolean,
) {
    PanelCard {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Download,
                    contentDescription = null,
                    tint = color,
                    modifier = Modifier.size(20.dp),
                )
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = pkg.displayName,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.labelLarge,
                    )
                    Text(
                        text = pkg.displayVersion,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }

            Spacer(Modifier.height(8.dp))

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (!pkg.arch.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_arch)}: ${pkg.arch}", fontSize = 11.sp)
                }
                if (!pkg.origin.isNullOrBlank()) {
                    Chip(text = "${stringResource(R.string.proxmox_origin)}: ${pkg.origin}", fontSize = 11.sp)
                }
                if (!pkg.`package`.isNullOrBlank() && pkg.`package` != pkg.title) {
                    Chip(text = pkg.`package`, fontSize = 11.sp)
                }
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
