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
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxServicesScreen(
    node: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val nodeServicesState by viewModel.nodeServicesState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.refreshingServices.collectAsStateWithLifecycle()

    fun refresh() = viewModel.fetchNodeServices(node)

    LaunchedEffect(node) { refresh() }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_services)) },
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
            modifier = Modifier.fillMaxSize().padding(padding),
        ) {
            when (val state = nodeServicesState) {
                UiState.Idle, UiState.Loading -> LoadingScreen()
                UiState.Offline ->
                    ErrorScreen(
                        message = stringResource(R.string.home_status_offline),
                        onRetry = { refresh() },
                    )
                is UiState.Error ->
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { refresh() },
                    )
                is UiState.Success ->
                    if (state.data.isEmpty()) {
                        ProxmoxEmptyState(Icons.Default.Settings, stringResource(R.string.proxmox_no_services))
                    } else {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(Spacing.l),
                            verticalArrangement = Arrangement.spacedBy(Spacing.s),
                        ) {
                            items(state.data, key = { it.service }) { service ->
                                PanelCard {
                                    PanelRow(
                                        title = service.name?.takeIf { it.isNotBlank() } ?: service.service,
                                        detail = service.description,
                                        modifier = Modifier.padding(horizontal = Spacing.l),
                                        trailing = { ServiceStateBadge(service.state) },
                                    )
                                }
                            }
                        }
                    }
            }
        }
    }
}

@Composable
private fun ServiceStateBadge(state: String?) {
    when (state?.lowercase()) {
        "running" -> StatusBadge(StatusTone.Ok, stringResource(R.string.proxmox_running))
        "stopped" -> StatusBadge(StatusTone.Unknown, stringResource(R.string.proxmox_stopped))
        else ->
            StatusBadge(
                StatusTone.Unknown,
                state?.takeIf { it.isNotBlank() } ?: stringResource(R.string.proxmox_unknown_status),
            )
    }
}
