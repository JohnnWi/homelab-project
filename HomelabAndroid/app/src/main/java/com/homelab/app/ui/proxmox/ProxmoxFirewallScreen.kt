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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxFirewallRule
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxFirewallScreen(
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val firewallRulesState by viewModel.firewallRulesState.collectAsStateWithLifecycle()
    val firewallOptionsState by viewModel.firewallOptionsState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val resources = androidx.compose.ui.platform.LocalContext.current.resources
    var isRefreshing by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        viewModel.fetchFirewallRules()
        viewModel.fetchFirewallOptions()
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchFirewallRules()
            viewModel.fetchFirewallOptions()
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_firewall)) },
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
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = { refresh() },
            modifier = Modifier.padding(padding),
        ) {
            Column(modifier = Modifier.fillMaxSize()) {
                // Firewall Toggle Card
                FirewallToggleCard(
                    optionsState = firewallOptionsState,
                    onToggle = { enable ->
                        viewModel.toggleFirewall(
                            enable = enable,
                            onSuccess = {
                                scope.launch {
                                    snackbarHostState.showSnackbar(
                                        resources.getString(if (enable) R.string.proxmox_firewall_on else R.string.proxmox_firewall_off),
                                    )
                                }
                            },
                        )
                    },
                )

                // Firewall Rules List
                when (val state = firewallRulesState) {
                    is UiState.Idle, is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = state.retryAction ?: { viewModel.fetchFirewallRules() },
                        )
                    }
                    is UiState.Success -> {
                        val rules = state.data
                        if (rules.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.Default.Shield,
                                title = stringResource(R.string.proxmox_no_rules),
                            )
                        } else {
                            LazyColumn(
                                modifier = Modifier.fillMaxSize(),
                                contentPadding = PaddingValues(16.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                items(rules, key = { it.pos ?: 0 }) { rule ->
                                    FirewallRuleCard(rule = rule, isDark = isDark)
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
private fun FirewallToggleCard(
    optionsState: UiState<com.homelab.app.data.remote.dto.proxmox.ProxmoxFirewallOptions>,
    onToggle: (Boolean) -> Unit,
) {
    PanelCard(modifier = Modifier.padding(16.dp, 8.dp, 16.dp, 8.dp)) {
        Row(
            modifier = Modifier.padding(16.dp).fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                Icons.Default.Shield,
                contentDescription = null,
                tint = ServiceType.PROXMOX.primaryColor,
                modifier = Modifier.size(24.dp),
            )
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = stringResource(R.string.proxmox_enable_firewall),
                    style = MaterialTheme.typography.labelLarge,
                )
                Text(
                    text =
                        when (optionsState) {
                            is UiState.Success ->
                                if (optionsState.data.isEnabled) {
                                    stringResource(
                                        R.string.proxmox_firewall_active,
                                    )
                                } else {
                                    stringResource(R.string.proxmox_firewall_disabled)
                                }
                            else -> stringResource(R.string.proxmox_loading_dots)
                        },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            when (optionsState) {
                is UiState.Success -> {
                    Switch(
                        checked = optionsState.data.isEnabled,
                        onCheckedChange = onToggle,
                    )
                }
                else -> {
                    CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                }
            }
        }
    }
}

@Composable
private fun FirewallRuleCard(
    rule: ProxmoxFirewallRule,
    isDark: Boolean,
) {
    val actionTone =
        when (rule.action?.uppercase()) {
            "ACCEPT" -> StatusTone.Ok
            "DROP" -> StatusTone.Error
            "REJECT" -> StatusTone.Warning
            else -> StatusTone.Unknown
        }

    PanelCard {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                // Action badge
                StatusBadge(
                    actionTone,
                    when (val value = rule.action?.uppercase()) {
                        "ACCEPT" -> stringResource(R.string.proxmox_accept)
                        "DROP" -> stringResource(R.string.proxmox_drop)
                        "REJECT" -> stringResource(R.string.proxmox_reject)
                        else -> value ?: stringResource(R.string.proxmox_na_label)
                    },
                )

                Spacer(Modifier.width(10.dp))

                // Direction
                val directionIcon =
                    when (rule.type?.lowercase()) {
                        "in" -> Icons.Default.Download
                        "out" -> Icons.Default.Upload
                        else -> Icons.Default.DeviceHub
                    }
                Icon(
                    directionIcon,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(Modifier.width(4.dp))
                Text(
                    text =
                        when (val value = rule.type?.uppercase()) {
                            "IN" -> stringResource(R.string.proxmox_in)
                            "OUT" -> stringResource(R.string.proxmox_out)
                            else -> value ?: stringResource(R.string.proxmox_na_label)
                        },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.labelSmall,
                )

                // Enabled indicator
                StatusDot(if (rule.isEnabled) StatusTone.Ok else StatusTone.Unknown)
            }

            // Source / Dest / Protocol / Port
            Column(Modifier.padding(top = 10.dp)) {
                if (!rule.source.isNullOrBlank()) {
                    DetailRow(icon = Icons.Default.LocationOn, label = stringResource(R.string.proxmox_source), value = rule.source)
                }
                if (!rule.dest.isNullOrBlank()) {
                    DetailRow(icon = Icons.Default.LocationOn, label = stringResource(R.string.proxmox_dest), value = rule.dest)
                }
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                    modifier = Modifier.padding(top = 4.dp),
                ) {
                    if (!rule.proto.isNullOrBlank()) {
                        SmallChip(text = rule.proto.uppercase())
                    }
                    if (!rule.dport.isNullOrBlank()) {
                        SmallChip(text = stringResource(R.string.proxmox_port, rule.dport.toString()))
                    }
                    if (!rule.iface.isNullOrBlank()) {
                        SmallChip(text = stringResource(R.string.proxmox_interface, rule.iface.toString()))
                    }
                }

                if (!rule.comment.isNullOrBlank()) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = rule.comment,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun DetailRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(13.dp),
        )
        Text(
            text = "$label:",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            style = MaterialTheme.typography.labelSmall,
        )
        Text(
            text = value,
            color = MaterialTheme.colorScheme.onSurface,
            fontFamily = FontFamily.Monospace,
            modifier = Modifier.weight(1f),
            style = MaterialTheme.typography.bodySmall,
        )
    }
}

@Composable
private fun SmallChip(text: String) {
    Tag(text)
}
