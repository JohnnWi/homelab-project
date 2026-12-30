package com.homelab.app.ui.proxmox

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.CallSplit
import androidx.compose.material.icons.automirrored.filled.Comment
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxNetworkInterface
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.StatusGray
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxNetworkScreen(
    node: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val networkState by viewModel.networkState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(node) {
        viewModel.fetchNetwork(node)
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchNetwork(node)
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(stringResource(R.string.proxmox_network_configuration))
                        Text(
                            node,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                },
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
                when (val state = networkState) {
                    is UiState.Idle -> {
                        LoadingScreen()
                    }
                    is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = { viewModel.fetchNetwork(node) },
                        )
                    }
                    is UiState.Offline -> {
                        ErrorScreen(
                            message = stringResource(R.string.error_network),
                            onRetry = { viewModel.fetchNetwork(node) },
                            isOffline = true,
                        )
                    }
                    is UiState.Success -> {
                        val interfaces = state.data
                        if (interfaces.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.Lan,
                                title = stringResource(R.string.proxmox_no_network),
                            )
                        } else {
                            LazyColumn(
                                modifier = Modifier.animateContentSize(),
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                items(interfaces, key = { it.iface }) { iface ->
                                    NetworkInterfaceCard(
                                        iface = iface,
                                        isDark = isDark,
                                        accentColor = serviceColor,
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
private fun NetworkInterfaceCard(
    iface: ProxmoxNetworkInterface,
    isDark: Boolean,
    accentColor: Color,
) {
    val (icon, typeLabel, typeColor) =
        when (iface.type?.lowercase()) {
            "bridge" -> Triple(Icons.Default.DeviceHub, "Bridge", accentColor)
            "bond" -> Triple(Icons.Default.Link, "Bond", accentColor)
            "eth" -> Triple(Icons.Default.Lan, "Ethernet", accentColor)
            "alias" -> Triple(Icons.AutoMirrored.Filled.CallSplit, "Alias", accentColor)
            else -> Triple(Icons.Default.Router, iface.type ?: stringResource(R.string.proxmox_unknown_status), accentColor)
        }

    PanelCard {
        Column(Modifier.padding(12.dp)) {
            // Header: Name + Type + Status indicators
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                    Icon(
                        icon,
                        contentDescription = null,
                        tint = typeColor,
                        modifier = Modifier.size(20.dp),
                    )
                    Spacer(Modifier.width(8.dp))
                    Column {
                        Text(iface.iface, style = MaterialTheme.typography.titleSmall)
                        Text(typeLabel, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.labelSmall)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (iface.isActive) {
                        StatusBadge(StatusTone.Ok, "Active")
                    }
                    if (iface.isAutostart) {
                        Tag("Autostart")
                    }
                }
            }

            Spacer(Modifier.height(10.dp))

            // IP Addresses
            if (iface.ipAddress != "-") {
                InfoRowWithIcon(icon = Icons.Default.Computer, label = "IPv4", value = iface.ipAddress)
            }
            if (iface.gateway != null) {
                InfoRowWithIcon(icon = Icons.Default.Route, label = "Gateway", value = iface.gateway)
            }
            if (iface.ipAddress6.isNotBlank()) {
                InfoRowWithIcon(icon = Icons.Default.Computer, label = "IPv6", value = iface.ipAddress6)
            }
            if (iface.gateway6 != null) {
                InfoRowWithIcon(icon = Icons.Default.Route, label = "Gateway6", value = iface.gateway6)
            }

            // Bond / Bridge details
            if (iface.type?.lowercase() == "bridge" && !iface.bridge_ports.isNullOrBlank()) {
                Spacer(Modifier.height(4.dp))
                InfoRowWithIcon(
                    icon = Icons.Default.DeviceHub,
                    label = stringResource(R.string.proxmox_bridge_ports),
                    value = iface.bridge_ports,
                )
            }
            if (iface.type?.lowercase() == "bond" && !iface.bond_mode.isNullOrBlank()) {
                Spacer(Modifier.height(4.dp))
                InfoRowWithIcon(icon = Icons.Default.Link, label = stringResource(R.string.proxmox_bond_mode), value = iface.bond_mode)
            }

            // Comments
            if (!iface.comments.isNullOrBlank()) {
                Spacer(Modifier.height(6.dp))
                HorizontalDivider(color = StatusGray.copy(alpha = 0.15f), modifier = Modifier.padding(vertical = 4.dp))
                Row(verticalAlignment = Alignment.Top) {
                    Icon(
                        Icons.AutoMirrored.Filled.Comment,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(14.dp).align(Alignment.CenterVertically),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        iface.comments,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun InfoRowWithIcon(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
            Icon(
                icon,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(13.dp),
            )
            Spacer(Modifier.width(6.dp))
            Text(
                label,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Text(value, modifier = Modifier.weight(1.5f), maxLines = 2, style = MaterialTheme.typography.labelSmall)
    }
}
